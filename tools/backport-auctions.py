#!/usr/bin/env python3
"""Backport past auction history into Marginator's auction log.

Reads TSM's accounting CSVs (sales, expiries, cancels) and ForeverLedger's
sales from every account under <WoW>/_forever_/WTF/Account, and writes them
into each account's SavedVariables/Marginator.lua as MarginatorDB.auctionLogs,
the shape Core/AuctionLog.lua records in-game
(docs/specs/2026-12-31-craft-today-strategies.md, "tools/backport-auctions.py").

Usage:
  python3 -I -B tools/backport-auctions.py [--wow DIR] [--dry-run --out DIR]

--wow      the _forever_ folder (default: the usual Windows, WSL or macOS path)
--dry-run  write nothing into the WTF folder; needs --out
--out      with --dry-run: the folder to write <account>/Marginator.lua into

Log out (or close the game) first: the game rewrites saved variables on
logout and would overwrite this. The script refuses to run while Wow.exe is
running, and copies Marginator.lua to Marginator.lua.bak-<timestamp> before
writing it. The game rewrites the file in its own format on the next logout.

What it writes, per character in MarginatorDB.snapshots:
- events from the last 28 days, source "backport", for items one of that
  character's learned recipes makes;
- each sale, cancel or expiry gets a 2h post at its own time minus 2h,
  because history has no post times;
- only events older than the character's oldest live or mail event, so a
  sale the game already logged is not counted twice;
- any earlier backport events for that character are replaced.
"""

import argparse
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import time

MAX_AGE = 28 * 86400
POST_SECONDS = 7200
AH_CUT = 0.05

HERE = os.path.dirname(os.path.abspath(__file__))


def load_samples():
    """tools/snapshot-samples.py as a module: its saved-variables reader and file finders."""
    path = os.path.join(HERE, "snapshot-samples.py")
    spec = importlib.util.spec_from_file_location("snapshot_samples", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


samples = load_samples()
read_saved_variables = samples.read_saved_variables


# ---------------------------------------------------------------- Lua writing

def lua_string(s):
    out = []
    for ch in s:
        code = ord(ch)
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif code < 32 or code == 127:
            out.append("\\%03d" % code)
        else:
            out.append(ch)
    return '"' + "".join(out) + '"'


def lua_number(v):
    if isinstance(v, int):
        return str(v)
    if v != v:
        return "(0/0)"
    if v == float("inf"):
        return "math.huge"
    if v == float("-inf"):
        return "-math.huge"
    # repr keeps a float a float ("5.0"), so the round trip is exact.
    return repr(v)


def lua_key(k):
    if isinstance(k, bool):
        return "[%s]" % ("true" if k else "false")
    if isinstance(k, (int, float)):
        return "[%s]" % lua_number(k)
    return "[%s]" % lua_string(k)


def lua_value(v, indent=0):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return lua_number(v)
    if isinstance(v, str):
        return lua_string(v)
    if isinstance(v, dict):
        if not v:
            return "{\n" + "\t" * indent + "}"
        pad = "\t" * (indent + 1)
        lines = ["%s%s = %s," % (pad, lua_key(k), lua_value(x, indent + 1)) for k, x in v.items()]
        return "{\n" + "\n".join(lines) + "\n" + "\t" * indent + "}"
    if isinstance(v, (list, tuple)):
        return lua_value({i + 1: x for i, x in enumerate(v)}, indent)
    raise TypeError("cannot write %r to Lua" % (v,))


def render_saved_variables(globals_):
    """Saved variables text for {globalName: value}, in the order given."""
    return "\n".join("%s = %s" % (name, lua_value(value)) for name, value in globals_.items()) + "\n"


# ---------------------------------------------------------------- reading sources

def as_list(t):
    """A Lua list read as {1: a, 2: b} back as [a, b]; anything else as []."""
    if isinstance(t, list):
        return t
    if not isinstance(t, dict):
        return []
    return [t[k] for k in sorted(k for k in t if isinstance(k, int) and not isinstance(k, bool))]


def parse_csv(text):
    """[{column: value}] for a TSM accounting CSV. TSM writes no quoting."""
    lines = [ln for ln in text.replace("\r", "").split("\n") if ln]
    if not lines:
        return []
    header = lines[0].split(",")
    return [dict(zip(header, ln.split(","))) for ln in lines[1:]]


def tsm_rows(tsm):
    """{"sale"|"cancel"|"expire": [row dict]} from one account's TSM saved variables."""
    kinds = {"csvSales": "sale", "csvCancelled": "cancel", "csvExpired": "expire"}
    out = {"sale": [], "cancel": [], "expire": []}
    for field, texts in samples.tsm_csvs(tsm).items():
        kind = kinds.get(field)
        if not kind:
            continue
        for text in texts:
            out[kind].extend(parse_csv(text))
    return out


def merge_across_accounts(per_account):
    """Rows identical across accounts collapse to one. Each row keeps its
    highest count in any one account, so two real sales in one account that
    look the same are both kept."""
    merged = {}
    for rows in per_account:
        counts = {}
        for row in rows:
            key = tuple(sorted(row.items()))
            counts[key] = counts.get(key, 0) + 1
        for key, count in counts.items():
            merged[key] = max(merged.get(key, 0), count)
    out = []
    for key, count in merged.items():
        out.extend([dict(key)] * count)
    return out


def to_int(text):
    try:
        return int(text)
    except (TypeError, ValueError):
        return None


# ---------------------------------------------------------------- characters

def split_key(key):
    """("Mrs Poppy", "PvP") from "Mrs Poppy-PvP"; the realm may be empty."""
    if "-" not in key:
        return key, ""
    name, realm = key.rsplit("-", 1)
    return name, realm


def name_matches(source_name, marginator_name):
    """A source character's name against a Marginator key's name part. Keys
    from before the full-name fix hold only the first word of a two-word name,
    so either an exact match or a first-word match counts. The game moves an
    old key's data to the full-name key the first time that character logs in."""
    if not source_name or not marginator_name:
        return False
    return source_name == marginator_name or source_name.split(" ")[0] == marginator_name


class CharacterMap:
    """Source character names to Marginator snapshot keys.

    A source name matching zero or several keys is skipped, and so is a key
    that several known source names match, since its rows could belong to
    either character."""

    def __init__(self, marginator_keys, known_source_names, warn):
        self.keys = sorted(marginator_keys)
        self.warn = warn
        self.warned = set()
        claims = {}
        for source in sorted(known_source_names):
            hits = [k for k in self.keys if name_matches(source, split_key(k)[0])]
            if len(hits) == 1:
                claims.setdefault(hits[0], set()).add(source)
        self.ambiguous = {k for k, names in claims.items() if len(names) > 1}
        for key in sorted(self.ambiguous):
            warn("skipping %s: it matches several characters (%s)" % (key, ", ".join(sorted(claims[key]))))

    def key_for(self, source_name, realm=""):
        hits = [k for k in self.keys if name_matches(source_name, split_key(k)[0])
                and (not realm or not split_key(k)[1] or split_key(k)[1] == realm)]
        if len(hits) == 1 and hits[0] not in self.ambiguous:
            return hits[0]
        if len(hits) != 1 and source_name not in self.warned:
            self.warned.add(source_name)
            self.warn("skipping rows for %s: it matches %d characters in Marginator" % (source_name, len(hits)))
        return None


# ---------------------------------------------------------------- crafted items

def crafted_by_character(snapshots):
    """{charKey: {itemID}} from each character's learned recipes, as in-game."""
    out = {}
    for key, professions in (snapshots or {}).items():
        items = set()
        for snapshot in (professions or {}).values():
            for recipe in ((snapshot or {}).get("recipes") or {}).values():
                if recipe.get("learned") and isinstance(recipe.get("outputItemID"), int):
                    items.add(recipe["outputItemID"])
        out[key] = items
    return out


HINT_KEY = re.compile(r"^(.+?)i:(\d+)$")


def item_names(snapshots, tsm_list):
    """{item name: itemID}: recipe names first (they match the item for most
    crafts), then names from TSM's auctionSaleHints keys ("<name>i:<id><price>")
    when exactly one crafted item ID fits."""
    names = {}
    crafted = set()
    for professions in (snapshots or {}).values():
        for snapshot in (professions or {}).values():
            for recipe in ((snapshot or {}).get("recipes") or {}).values():
                item = recipe.get("outputItemID")
                if isinstance(item, int):
                    crafted.add(item)
                    if isinstance(recipe.get("name"), str):
                        names.setdefault(recipe["name"], item)
    for tsm in tsm_list:
        for key, value in ((tsm or {}).get("TradeSkillMasterDB") or {}).items():
            if not key.endswith("@auctionSaleHints") or not isinstance(value, dict):
                continue
            for hint in value:
                m = HINT_KEY.match(hint) if isinstance(hint, str) else None
                if not m or m.group(1) in names:
                    continue
                fits = [i for i in crafted if m.group(2).startswith(str(i))]
                if len(fits) == 1:
                    names[m.group(1)] = fits[0]
    return names


# ---------------------------------------------------------------- building events

def ledger_sales(ledger_rows, names, chars):
    """Sales from ForeverLedger rows: [(charKey, event)]. `a` is copper after
    the cut and the deposit refund, so gross is a + cut."""
    out = []
    skipped = 0
    for row in ledger_rows:
        units, at, after = row.get("q"), row.get("t"), row.get("a")
        item = names.get(row.get("n"))
        if not isinstance(units, int) or units < 1 or not isinstance(at, (int, float)) or item is None:
            skipped += 1
            continue
        name, realm = split_key(row.get("c") or "")
        key = chars.key_for(name, realm)
        if not key:
            continue
        cut = row.get("cut") if isinstance(row.get("cut"), int) else None
        gross = after + (cut or 0) if isinstance(after, int) else None
        event = {"at": int(at), "kind": "sale", "itemID": item, "units": units, "source": "backport"}
        if gross is not None:
            event["gross"] = gross
            event["price"] = gross // units
        if cut is not None:
            event["cut"] = cut
        if isinstance(row.get("dep"), int):
            event["_deposit"] = row["dep"]
        out.append((key, event))
    return out, skipped


def tsm_events(rows, kind, chars):
    out = []
    for row in rows:
        if kind == "sale" and row.get("source") not in (None, "Auction"):
            continue
        item = samples.item_id(row.get("itemString"))
        units, at = to_int(row.get("quantity")), to_int(row.get("time"))
        if item is None or units is None or units < 1 or at is None:
            continue
        key = chars.key_for(row.get("player") or "")
        if not key:
            continue
        event = {"at": at, "kind": kind, "itemID": item, "units": units, "source": "backport"}
        if kind == "sale":
            price = to_int(row.get("price"))
            if price is not None:
                event["price"] = price
                event["gross"] = price * units
                event["cut"] = int(round(price * units * AH_CUT))
        out.append((key, event))
    return out


def dedupe_sales(ledger, tsm):
    """ForeverLedger and TSM log many of the same sales, but their rows rarely
    line up: ForeverLedger has one row per mail, timed when it was looted,
    while TSM merges stacks and backdates from the mail's days left. Pairing
    rows by units and time misses most pairs and counts those sales twice.
    So per character and item, the source with more units sold is kept and
    the other's sales of that item are dropped. A tie keeps ForeverLedger, so
    a ledger and a TSM sale of the same units are one sale with the ledger's
    money. Pass only rows from the window being written.
    Returns (sales, items where both sources had sales)."""
    def item_key(pair):
        return pair[0], pair[1]["itemID"]

    totals = {}
    for source, pairs in (("ledger", ledger), ("tsm", tsm)):
        for pair in pairs:
            units = totals.setdefault(item_key(pair), {"ledger": 0, "tsm": 0})
            units[source] += pair[1]["units"]
    keep_ledger = {k for k, units in totals.items() if units["ledger"] >= units["tsm"]}
    both = sum(1 for units in totals.values() if units["ledger"] and units["tsm"])
    sales = [p for p in ledger if item_key(p) in keep_ledger] + [p for p in tsm if item_key(p) not in keep_ledger]
    return sales, both


def recent(pairs, now):
    """The (charKey, event) pairs inside the window written."""
    return [p for p in pairs if now - p[1]["at"] <= MAX_AGE]


def with_posts(closes):
    """Each close preceded by a 2h post of its units at its own time minus 2h."""
    events = []
    for close in closes:
        post = {"at": close["at"] - POST_SECONDS, "kind": "post", "itemID": close["itemID"],
                "units": close["units"], "duration": POST_SECONDS, "source": "backport"}
        if close.get("price") is not None:
            post["price"] = close["price"]
        deposit = close.pop("_deposit", None)
        if deposit is not None:
            post["deposit"] = deposit
        events.append(post)
        events.append(close)
    events.sort(key=lambda e: (e["at"], 0 if e["kind"] == "post" else 1))
    return events


def merge_log(existing, closes, now):
    """The character's new event list: backport events older than its oldest
    non-backport event, then its other events in their recorded order."""
    kept = [e for e in as_list((existing or {}).get("events")) if isinstance(e, dict) and e.get("source") != "backport"]
    oldest = min((e["at"] for e in kept if isinstance(e.get("at"), (int, float))), default=None)
    recent = [c for c in closes if now - c["at"] <= MAX_AGE and (oldest is None or c["at"] < oldest)]
    backport = [e for e in with_posts(recent) if oldest is None or e["at"] < oldest]
    return {"events": backport + kept}


# ---------------------------------------------------------------- safety

def game_running():
    """True when Wow.exe is running. From WSL this asks Windows through cmd.exe."""
    if os.name == "nt":
        command = ["tasklist", "/NH", "/FO", "CSV"]
    elif shutil.which("cmd.exe"):
        command = ["cmd.exe", "/c", "tasklist", "/NH", "/FO", "CSV"]
    else:
        command = ["ps", "-A", "-o", "comm="]
    try:
        output = subprocess.run(command, capture_output=True, text=True, timeout=30).stdout
    except (OSError, subprocess.SubprocessError) as error:
        raise SystemExit("could not check whether the game is running: %s" % error)
    lowered = output.lower()
    return "wow.exe" in lowered or "world of warcraft" in lowered


# ---------------------------------------------------------------- main

def accounts(wow):
    root = os.path.join(wow, "WTF", "Account")
    found = []
    for name in sorted(os.listdir(root)):
        sv = os.path.join(root, name, "SavedVariables")
        if re.fullmatch(r"\d{5,}#\d+", name) and os.path.isdir(sv):
            found.append((name, sv))
    if not found:
        raise SystemExit("no account with saved variables under %s" % root)
    return found


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--wow")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--out")
    args = ap.parse_args(argv)
    if args.dry_run != bool(args.out):
        raise SystemExit("--dry-run and --out go together")

    def warn(msg):
        print("warning: " + msg, file=sys.stderr, flush=True)

    if game_running():
        raise SystemExit("Wow.exe is running; log out and close the game first")

    wow = args.wow or samples.default_wow()
    now = int(time.time())
    found = accounts(wow)

    tsm_by_account, ledger_rows, marginator = [], [], {}
    source_names = set()
    seen_ledger = set()
    for name, sv in found:
        tsm_path = os.path.join(sv, "TradeSkillMaster.lua")
        if os.path.isfile(tsm_path):
            tsm = read_saved_variables(tsm_path)
            tsm_by_account.append(tsm)
            for key in (tsm.get("TradeSkillMasterDB") or {}):
                m = re.match(r"^[sc]@(.+?) - ", key)
                if m:
                    source_names.add(m.group(1))
        ledger_path = os.path.join(sv, "ForeverLedger.lua")
        if os.path.isfile(ledger_path):
            ledger = read_saved_variables(ledger_path).get("ForeverLedgerDB") or {}
            for key in (ledger.get("chars") or {}):
                source_names.add(split_key(key)[0])
            for row in as_list(ledger.get("sales")):
                if not isinstance(row, dict):
                    continue
                identity = tuple(sorted((k, v) for k, v in row.items() if not isinstance(v, dict)))
                if identity in seen_ledger:
                    continue
                seen_ledger.add(identity)
                ledger_rows.append(row)
        marginator_path = os.path.join(sv, "Marginator.lua")
        if os.path.isfile(marginator_path):
            marginator[name] = marginator_path

    per_kind = {"sale": [], "cancel": [], "expire": []}
    for tsm in tsm_by_account:
        for kind, rows in tsm_rows(tsm).items():
            per_kind[kind].append(rows)
    tsm_merged = {kind: merge_across_accounts(rows) for kind, rows in per_kind.items()}
    for rows in tsm_merged.values():
        source_names.update(r.get("player") for r in rows if r.get("player"))

    if not marginator:
        raise SystemExit("no Marginator.lua under any account; /reload once with Marginator enabled")

    for account, path in marginator.items():
        saved = read_saved_variables(path)
        db = saved.get("MarginatorDB")
        if not isinstance(db, dict):
            warn("%s: no MarginatorDB, skipped" % account)
            continue
        snapshots = db.get("snapshots") or {}
        chars = CharacterMap(snapshots.keys(), source_names, warn)
        names = item_names(snapshots, tsm_by_account)
        crafted = crafted_by_character(snapshots)

        ledger, unnamed = ledger_sales(ledger_rows, names, chars)
        tsm_sales = tsm_events(tsm_merged["sale"], "sale", chars)
        sales, matched = dedupe_sales(recent(ledger, now), recent(tsm_sales, now))
        closes = sales + tsm_events(tsm_merged["cancel"], "cancel", chars) \
            + tsm_events(tsm_merged["expire"], "expire", chars)

        logs = db.get("auctionLogs") if isinstance(db.get("auctionLogs"), dict) else {}
        print("%s: %d ledger rows with no known crafted item name; %d items had sales in both sources; each kept the source with more units"
              % (account, unnamed, matched))
        for key in sorted(snapshots):
            if key in chars.ambiguous:
                continue
            mine = [dict(c) for k, c in closes if k == key and c["itemID"] in crafted.get(key, set())]
            log = merge_log(logs.get(key), mine, now)
            logs[key] = log
            report(account, key, log)
        db["auctionLogs"] = logs

        text = render_saved_variables(saved)
        if args.dry_run:
            target = os.path.join(args.out, account, "Marginator.lua")
            os.makedirs(os.path.dirname(target), exist_ok=True)
        else:
            target = path
            backup = "%s.bak-%s" % (path, time.strftime("%Y%m%d-%H%M%S"))
            shutil.copy2(path, backup)
            print("backed up %s" % backup)
        with open(target, "w", encoding="latin-1", newline="\n") as f:
            f.write(text)
        print("wrote %s" % target)


def report(account, key, log):
    """Counts per item: units sold, cancelled, expired and posted."""
    counts = {}
    for e in log["events"]:
        if e.get("source") != "backport":
            continue
        c = counts.setdefault(e["itemID"], {"post": 0, "sale": 0, "cancel": 0, "expire": 0, "rows": 0})
        c[e["kind"]] += e["units"]
        if e["kind"] != "post":
            c["rows"] += 1
    if not counts:
        print("  %s %s: nothing to backport" % (account, key))
        return
    print("  %s %s:" % (account, key))
    for item in sorted(counts):
        c = counts[item]
        print("    %7d  sold %5d  cancelled %5d  expired %5d  posted %5d  (%d closes)"
              % (item, c["sale"], c["cancel"], c["expire"], c["post"], c["rows"]))


if __name__ == "__main__":
    main()
