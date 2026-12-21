#!/usr/bin/env python3
"""Write trimmed, anonymized samples of Auctionator, TSM and ForeverLedger data.

The samples land in docs/addons/<source>.sample.lua, next to the doc that
explains them, so an agent without the game (for example a cloud session) can
see the real shape of the data Marginator reads.

Usage:
  python3 tools/snapshot-samples.py [--wow DIR] [--account NAME] [--out DIR]
                                    [--recipes N] [--keep N]

--wow      the _forever_ folder (default: the usual Windows, WSL or macOS path)
--account  the WTF/Account folder to read (default: the one with the most data)
--out      where to write (default: docs/addons next to this script's repo)
--recipes  how many learned recipes seed the sample item set (default 10)
--keep     entries kept from a long list, a table not keyed by item, or a CSV
           with no item column such as csvExpense (default 5)

Runs on Python 3.8+ with no packages. The game does not need to be running, but
saved variables are only written at logout or /reload, so do one first.

Item set: the script picks learned recipes from ForeverLedger whose crafted
item has both an Auctionator price and a TSM region sale row. With TSM saved
variables present, the crafted item must also have at least one csvSales row
and at least one csvExpired or csvCancelled row, so its sale rate can be
worked out by hand from the sample. Their crafted items and reagents form one
item set, and every source is trimmed to it, so a sample recipe can be priced
end to end from the files. Item CSVs keep every row for the item set.

Anonymizing: the owner's characters become Alt1, Alt2 and so on. Other
players' names become Player1, Player2. Chat messages are dropped. Player GUIDs
are zeroed. The script fails if a known name survives into the output.
"""

import argparse
import os
import re
import struct
import sys
import time

# ---------------------------------------------------------------- Lua reading

TOKEN = re.compile(r"""
 (?P<ws>\s+|--\[(?P<ceq>=*)\[.*?\](?P=ceq)\]|--[^\n]*)
|(?P<lstr>\[(?P<eq>=*)\[.*?\](?P=eq)\])
|(?P<str>"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')
|(?P<num>-?(?:0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?))
|(?P<name>[A-Za-z_][A-Za-z0-9_]*)
|(?P<op>[{}\[\]=,;()])
""", re.X | re.S)

ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'",
           "\n": "\n", "a": "\a", "b": "\b", "f": "\f", "v": "\v"}


def unquote(text):
    body, out, i = text[1:-1], [], 0
    while i < len(body):
        c = body[i]
        if c != "\\":
            out.append(c)
            i += 1
            continue
        nxt = body[i + 1]
        if nxt.isdigit():
            digits = re.match(r"\d{1,3}", body[i + 1:]).group()
            out.append(chr(int(digits)))
            i += 1 + len(digits)
        else:
            out.append(ESCAPES.get(nxt, nxt))
            i += 2
    return "".join(out)


def tokenize(src):
    tokens, pos = [], 0
    for m in TOKEN.finditer(src):
        if m.start() != pos:
            raise ValueError("cannot read Lua at offset %d: %r" % (pos, src[pos:pos + 40]))
        pos = m.end()
        kind = m.lastgroup
        if kind == "ws" or kind == "ceq":
            continue
        if kind == "eq":
            kind = "lstr"
        tokens.append((kind, m.group(kind)))
    if pos != len(src):
        raise ValueError("cannot read Lua at offset %d" % pos)
    return tokens


class LuaReader:
    """Reads the subset of Lua that saved variables and TSM's AppData use."""

    def __init__(self, src):
        self.tokens = tokenize(src)
        self.i = 0

    def peek(self, ahead=0):
        j = self.i + ahead
        return self.tokens[j] if j < len(self.tokens) else (None, None)

    def take(self):
        tok = self.tokens[self.i]
        self.i += 1
        return tok

    def expect(self, text):
        _, got = self.take()
        if got != text:
            raise ValueError("expected %r, got %r" % (text, got))

    def value(self):
        kind, text = self.take()
        if kind == "str":
            return unquote(text)
        if kind == "lstr":
            level = text.index("[", 1)
            return text[level + 1:-(level + 1)]
        if kind == "num":
            if re.fullmatch(r"-?(0[xX][0-9a-fA-F]+|\d+)", text):
                return int(text, 0)
            return float(text)
        if text == "nil":
            return None
        if text == "true":
            return True
        if text == "false":
            return False
        if text == "{":
            return self.table()
        raise ValueError("unexpected %r" % text)

    def table(self):
        out, index = {}, 1
        while True:
            kind, text = self.peek()
            if text == "}":
                self.take()
                return out
            if text == "[":
                self.take()
                key = self.value()
                self.expect("]")
                self.expect("=")
                out[key] = self.value()
            elif kind == "name" and self.peek(1)[1] == "=":
                self.take()
                self.take()
                out[text] = self.value()
            else:
                out[index] = self.value()
                index += 1
            if self.peek()[1] in (",", ";"):
                self.take()


def read_saved_variables(path):
    """Returns {globalName: value}. Strings are byte strings held as latin-1 text."""
    with open(path, encoding="latin-1") as f:
        reader = LuaReader(f.read())
    out = {}
    while reader.i < len(reader.tokens):
        _, name = reader.take()
        reader.expect("=")
        out[name] = reader.value()
    return out


# ---------------------------------------------------------------- CBOR (Auctionator)

def cbor_decode(data):
    value, _ = _cbor(data, 0)
    return value


def _cbor(b, i):
    head = b[i]
    i += 1
    major, info = head >> 5, head & 31
    if major == 7:
        simple = {20: False, 21: True, 22: None, 23: None}
        if info in simple:
            return simple[info], i
        if info not in (25, 26, 27):
            raise ValueError("CBOR simple value %d is not handled" % info)
        fmt = {25: ">e", 26: ">f", 27: ">d"}[info]
        size = struct.calcsize(fmt)
        return struct.unpack(fmt, b[i:i + size])[0], i + size
    if info == 31:
        raise ValueError("indefinite-length CBOR is not handled")
    if info < 24:
        n = info
    else:
        size = {24: 1, 25: 2, 26: 4, 27: 8}[info]
        n = int.from_bytes(b[i:i + size], "big")
        i += size
    if major == 0:
        return n, i
    if major == 1:
        return -1 - n, i
    if major in (2, 3):
        return b[i:i + n].decode("latin-1"), i + n
    if major == 4:
        out = {}
        for k in range(n):
            out[k + 1], i = _cbor(b, i)
        return out, i
    if major == 5:
        out = {}
        for _ in range(n):
            key, i = _cbor(b, i)
            out[key], i = _cbor(b, i)
        return out, i
    if major == 6:
        if n in (2, 3):
            raise ValueError("CBOR bignum (tag %d) is not handled" % n)
        return _cbor(b, i)
    raise ValueError("CBOR major type %d" % major)


def decode_auctionator_realm(realm):
    """A realm is either a plain table or {serialized=true, [1..n]=CBOR parts}."""
    if not isinstance(realm, dict) or not realm.get("serialized"):
        return realm
    return _auctionator_parts(realm)


def _auctionator_parts(raw):
    # Mirrors DeserializeParts in Auctionator's Source/Variables/Main.lua,
    # including its fallbacks for parts that were stored already decoded or
    # serialized twice.
    merged, index = {}, 1
    while index in raw:
        part = raw[index]
        if isinstance(part, dict) and (part.get("serialized") or isinstance(raw.get(1), str)):
            data = _auctionator_parts(part)
        elif isinstance(part, dict):
            data = part
        else:
            data = cbor_decode(part.encode("latin-1"))
            if isinstance(data, dict) and data.get("serialized"):
                data = _auctionator_parts(data)
        merged.update(data)
        index += 1
    return merged


# ---------------------------------------------------------------- TSM AppData

APPDATA_LINE = re.compile(r'LoadData\("([^"]+)","([^"]+)",\[\[return (.*?)\]\]\)', re.S)
APPDATA_ROW = re.compile(r'\{"?([^,"]+)"?,([^}]+)\}')


def tsm_base32(text):
    # Same as LibTSMService AuctionDB UnpackData: values over 6 digits are split.
    if len(text) > 6:
        return int(text[-6:], 32) + int(text[:-6], 32) * (2 ** 30)
    return int(text, 32)


def read_appdata(path):
    """Returns a list of blocks: {kind, realm, meta, rows: {itemString: [raw...]}}."""
    with open(path, encoding="latin-1") as f:
        src = f.read()
    blocks = []
    for m in APPDATA_LINE.finditer(src):
        kind, realm, body = m.groups()
        split = body.find(",data={")
        if split < 0:
            blocks.append({"kind": kind, "realm": realm, "meta": LuaReader(body).value(), "rows": None})
            continue
        meta = LuaReader(body[:split] + "}").value()
        rows = {}
        for item, rest in APPDATA_ROW.findall(body[split + len(",data={"):-1]):
            rows[item] = rest.split(",")
        blocks.append({"kind": kind, "realm": realm, "meta": meta, "rows": rows})
    return blocks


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
        elif code < 32 or code == 127:
            out.append("\\%03d" % code)
        else:
            out.append(ch)
    return '"' + "".join(out) + '"'


def sort_key(k):
    return (0, k, "") if isinstance(k, (int, float)) and not isinstance(k, bool) else (1, 0, str(k))


def lua_value(v, indent=0):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        if v != v:
            return "(0/0)"
        if v in (float("inf"), float("-inf")):
            return "math.huge" if v > 0 else "-math.huge"
        return repr(v) if v != int(v) else str(int(v))
    if isinstance(v, int):
        return str(v)
    if isinstance(v, str):
        return lua_string(v)
    if not v:
        return "{}"
    keys = sorted(v, key=sort_key)
    flat = all(not isinstance(x, dict) for x in v.values())
    # Short tables of plain values go on one line: {2672, 1} or {a = 975, src = "scan"}.
    if flat and is_list(v) and len(v) <= 20:
        return "{" + ", ".join(lua_value(v[k]) for k in keys) + "}"
    if flat and len(v) <= 6:
        return "{" + ", ".join("%s = %s" % (lua_key(k), lua_value(v[k])) for k in keys) + "}"
    pad = "\t" * (indent + 1)
    lines = ["%s%s = %s," % (pad, lua_key(k), lua_value(v[k], indent + 1)) for k in keys]
    return "{\n" + "\n".join(lines) + "\n" + "\t" * indent + "}"


LUA_KEYWORDS = {"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in",
                "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while"}


def lua_key(k):
    if isinstance(k, str) and re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", k) and k not in LUA_KEYWORDS:
        return k
    return "[%s]" % (lua_string(k) if isinstance(k, str) else lua_value(k))


def render_lua(header, assignments):
    parts = ["-- " + line if line else "--" for line in header.strip().split("\n")]
    parts.append("")
    for name, value in assignments:
        parts.append("%s = %s" % (name, lua_value(value)))
        parts.append("")
    return "\n".join(parts)


# ---------------------------------------------------------------- trimming

def item_id(key):
    """The item ID inside a key such as 2589, "2589", "i:2589" or "gr:9841:11"."""
    if isinstance(key, bool):
        return None
    if isinstance(key, int):
        return key
    if isinstance(key, str):
        m = re.fullmatch(r"(?:[a-z]+:)?(\d+)(?::.*)?", key)
        if m:
            return int(m.group(1))
    return None


def is_list(t):
    return bool(t) and all(isinstance(k, int) and not isinstance(k, bool) for k in t) \
        and sorted(t) == list(range(1, len(t) + 1))


def mentions(value, ids, names):
    """True when a record refers to a sample item, recipe or name."""
    if isinstance(value, dict):
        return any(mentions(v, ids, names) for v in value.values())
    if isinstance(value, bool):
        return False
    if isinstance(value, int):
        return value in ids
    if isinstance(value, str):
        return value.lower() in names or item_id(value) in ids
    return False


class Trimmer:
    """Cuts big tables down to the sample set without changing their shape."""

    BIG = 20  # an item-, recipe- or day-keyed table longer than this is trimmed
    BIG_NAMED = 200  # any other table longer than this is too (settings tables are shorter)

    def __init__(self, ids, names, keep):
        self.ids = ids
        self.names = {n.lower() for n in names}
        self.keep = keep

    def trim(self, v):
        if not isinstance(v, dict):
            return v
        # Only lists of records (logs, sessions) are cut. Lists of plain values
        # are tuples such as {itemID, qty} or a recipe's reagents: keep them whole.
        records = is_list(v) and all(isinstance(x, dict) for x in v.values())
        if records and len(v) > self.keep:
            entries = [v[i] for i in sorted(v)]
            chosen = {i for i, x in enumerate(entries) if mentions(x, self.ids, self.names)}
            chosen = set(sorted(chosen)[:self.keep])
            for i in range(len(entries)):
                if len(chosen) >= self.keep:
                    break
                chosen.add(i)
            # Original order is kept, so time-ordered logs stay in order.
            return {n + 1: self.trim(entries[i]) for n, i in enumerate(sorted(chosen))}
        keyed_by_item = all(item_id(k) is not None for k in v)
        if (keyed_by_item and len(v) > self.BIG) or len(v) > self.BIG_NAMED:
            keys = [k for k in v if item_id(k) in self.ids or (isinstance(k, str) and k.lower() in self.names)]
            if not keys:
                keys = sorted(v, key=sort_key)[:self.keep]
            return {k: self.trim(v[k]) for k in keys}
        return {k: self.trim(x) for k, x in v.items()}


# ---------------------------------------------------------------- anonymizing

# Fields known to hold another player's name, and fields holding free text.
OTHER_PLAYER_KEYS = ("who", "b", "buyer", "seller", "sender", "owner", "otherPlayer")
FREE_TEXT_KEYS = ("msg", "note", "body", "text", "subject")


class Anonymizer:
    GUID = re.compile(r"Player-\d+-[0-9A-Fa-f]{8}")
    BNET = re.compile(r"[^\s#]+#\d{4,5}\b")

    def __init__(self, own_names):
        self.own = {}
        for i, name in enumerate(sorted(set(own_names))):
            self.own[name] = "Alt%d" % (i + 1)
        # Longest first, so a full name is replaced before a shorter one inside it.
        patterns = []
        for name in sorted(self.own, key=len, reverse=True):
            for form in sorted({name, name.replace(" ", "-"), name.replace(" ", "")}, key=len, reverse=True):
                patterns.append((re.compile(r"(?<![A-Za-z])%s(?![a-z])" % re.escape(form)), self.own[name]))
        self.patterns = patterns
        self.others = {}

    # TSM writes these in otherPlayer for vendor rows (LibTSMService Ledger/Transactions.lua). They are
    # not players, and a game word like "Merchant's Favor" would trip the leak check on them.
    NOT_PLAYERS = {"Merchant"}

    def other(self, name):
        if not name or name in self.NOT_PLAYERS:
            return name
        if name in self.own:
            return self.own[name]
        if name not in self.others:
            self.others[name] = "Player%d" % (len(self.others) + 1)
        return self.others[name]

    def text(self, s):
        s = self.GUID.sub("Player-0000-00000000", s)
        s = self.BNET.sub("Player#0000", s)
        for pattern, alias in self.patterns:
            s = pattern.sub(alias, s)
        return s

    def walk(self, v, other_keys=OTHER_PLAYER_KEYS, drop_keys=FREE_TEXT_KEYS):
        if isinstance(v, str):
            return self.text(v)
        if not isinstance(v, dict):
            return v
        out = {}
        for k, x in v.items():
            if k in drop_keys and isinstance(x, str):
                out[k] = "(chat message removed)"
            elif k in other_keys and isinstance(x, str):
                out[k] = self.other(x)
            else:
                nk = self.text(k) if isinstance(k, str) else k
                out[nk] = self.walk(x, other_keys, drop_keys)
        return out

    def csv(self, text, other_columns):
        lines = text.split("\n")
        if not lines:
            return text
        header = lines[0].split(",")
        cols = [header.index(c) for c in other_columns if c in header]
        out = [lines[0]]
        for line in lines[1:]:
            cells = line.split(",")
            for c in cols:
                if c < len(cells):
                    cells[c] = self.other(cells[c])
            out.append(self.text(",".join(cells)))
        return "\n".join(out)

    def leaks(self, body, extra=()):
        """Names from the source that survive in body. Runs before anything is written."""
        # Full names, plus each part of the owner's character names on its own,
        # matched as whole words so "Ash" does not trip on "Ashen".
        # The owner's names match in any case. Other players' names and account IDs
        # match exactly, so an NPC "Merchant" learned as a customer does not trip
        # on src = "merchant".
        own = set(self.own)
        for name in self.own:
            own.update(p for p in re.split(r"[ -]", name) if len(p) > 2)
        exact = (set(self.others) | set(extra)) - own

        def found(w, flags):
            return re.search(r"(?<![A-Za-z0-9])%s(?![A-Za-z0-9])" % re.escape(w), body, flags)
        return sorted([w for w in own if found(w, re.I)] + [w for w in exact if found(w, 0)])


# ---------------------------------------------------------------- locating files

def default_wow():
    candidates = [
        "/mnt/c/Program Files (x86)/World of Warcraft/_forever_",
        r"C:\Program Files (x86)\World of Warcraft\_forever_",
        "/Applications/World of Warcraft/_forever_",
    ]
    for c in candidates:
        if os.path.isdir(c):
            return c
    raise SystemExit("could not find the _forever_ folder; pass --wow")


def pick_account(wow, wanted):
    root = os.path.join(wow, "WTF", "Account")
    if wanted:
        path = os.path.join(root, wanted)
        if not os.path.isdir(os.path.join(path, "SavedVariables")):
            raise SystemExit("no saved variables for account %s under %s" % (wanted, root))
        return path
    best, best_size = None, -1
    for name in os.listdir(root):
        sv = os.path.join(root, name, "SavedVariables")
        if not os.path.isdir(sv):
            continue
        size = sum(os.path.getsize(os.path.join(sv, f)) for f in os.listdir(sv) if f.endswith(".lua"))
        if size > best_size:
            best, best_size = os.path.join(root, name), size
    if not best:
        raise SystemExit("no account with saved variables under %s" % root)
    return best


# ---------------------------------------------------------------- sample set

def tsm_csvs(tsm):
    """{field: [csv text, ...]} for every accounting CSV in TSM saved variables, e.g. "csvSales"."""
    found = {}
    for key, v in ((tsm or {}).get("TradeSkillMasterDB") or {}).items():
        if "@internalData@csv" in key and isinstance(v, str):
            found.setdefault(key.rsplit("@", 1)[-1], []).append(v)
    return found


def csv_items(texts):
    """Item IDs in the first column of CSVs keyed by itemString."""
    ids = set()
    for text in texts:
        lines = text.split("\n")
        if not lines or lines[0].split(",")[0] != "itemString":
            continue
        for ln in lines[1:]:
            i = item_id(ln.split(",")[0])
            if i is not None:
                ids.add(i)
    return ids


def sold_items(tsm):
    """Items with real sale history: a sale plus an expiry or cancel. None without TSM."""
    if tsm is None:
        return None
    csvs = tsm_csvs(tsm)
    unsold = csv_items(csvs.get("csvExpired", [])) | csv_items(csvs.get("csvCancelled", []))
    return csv_items(csvs.get("csvSales", [])) & unsold


def pick_recipes(ledger, auction_prices, region_sale, count, sold=None):
    """Learned recipes whose crafted item is priced by both Auctionator and TSM.

    With sold (a set of item IDs), the crafted item must also be in it.
    Takes the priciest crafted item in each profession in turn, so the sample
    looks like what the Craft today tab would rank, not starter recipes.
    """
    found = {}
    for char in (ledger.get("chars") or {}).values():
        for prof, info in (char.get("profs") or {}).items():
            recipes = info.get("recipes")
            if not isinstance(recipes, dict):
                continue
            for spell, r in recipes.items():
                out = r.get("out") if isinstance(r, dict) else None
                if (out and str(out) in auction_prices and r.get("r")
                        and (region_sale is None or str(out) in region_sale)
                        and (sold is None or item_id(out) in sold)):
                    found.setdefault(prof, {})[spell] = r
    def price(item):
        entry = auction_prices.get(str(item))
        return entry.get("m", 0) if isinstance(entry, dict) else 0

    picked = {}
    # Round-robin across professions so one profession does not fill the set.
    profs = sorted(found)
    while len(picked) < count and any(found[p] for p in profs):
        for p in profs:
            if found[p] and len(picked) < count:
                spell = max(found[p], key=lambda sp: (price(found[p][sp]["out"]), -sp))
                picked[spell] = (p, found[p].pop(spell))
    return picked


# ---------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--wow")
    ap.add_argument("--account")
    ap.add_argument("--out")
    ap.add_argument("--recipes", type=int, default=10)
    ap.add_argument("--keep", type=int, default=5)
    args = ap.parse_args()

    wow = args.wow or default_wow()
    account = pick_account(wow, args.account)
    sv = os.path.join(account, "SavedVariables")
    out_dir = args.out or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "docs", "addons")
    os.makedirs(out_dir, exist_ok=True)

    def step(msg):
        print(msg, file=sys.stderr, flush=True)

    def required(path, what):
        if not os.path.isfile(path):
            raise SystemExit("%s not found: %s" % (what, path))
        return path

    def optional(path, what):
        if os.path.isfile(path):
            return path
        step("skipping %s: %s not found" % (what, path))
        return None

    # ForeverLedger is required: the sample recipes come from its recipe lists.
    step("reading Auctionator")
    auctionator = read_saved_variables(required(os.path.join(sv, "Auctionator.lua"), "Auctionator saved variables"))
    step("reading ForeverLedger")
    ledger = read_saved_variables(required(os.path.join(sv, "ForeverLedger.lua"), "ForeverLedger saved variables"
                                           " (it picks the sample recipes)")).get("ForeverLedgerDB", {})
    tsm_path = optional(os.path.join(sv, "TradeSkillMaster.lua"), "TSM saved variables")
    if tsm_path:
        step("reading TradeSkillMaster")
    tsm = read_saved_variables(tsm_path) if tsm_path else None
    appdata_path = optional(os.path.join(wow, "Interface", "AddOns", "TradeSkillMaster_AppHelper", "AppData.lua"),
                            "TSM AppData")
    appdata = read_appdata(appdata_path) if appdata_path else None

    # Auctionator: decode every realm, keep the one with data.
    price_db = auctionator.get("AUCTIONATOR_PRICE_DATABASE") or {}
    realms = {k: decode_auctionator_realm(v) for k, v in price_db.items() if k != "__dbversion"}
    if not realms:
        raise SystemExit("Auctionator has no price data yet; scan at the auction house, then /reload")
    main_realm = max(realms, key=lambda k: len(realms[k]) if isinstance(realms[k], dict) else 0)
    prices = realms[main_realm]
    region_sale = next((b["rows"] for b in appdata or [] if b["kind"] == "AUCTIONDB_REGION_SALE"), None)

    sold = sold_items(tsm)
    if sold is not None:
        step("%d items have TSM sales plus an expiry or cancel" % len(sold))
    recipes = pick_recipes(ledger, prices, region_sale, args.recipes, sold)
    ids, names = set(), set()
    for spell, (_, r) in recipes.items():
        ids.update([spell, r["out"]])
        names.add(r.get("n", ""))
        for reagent in r["r"].values():
            ids.add(reagent[1])
    item_ids = {i for i in ids if i not in recipes}
    step("sample: %d recipes, %d items" % (len(recipes), len(item_ids)))

    own = set()
    for key, char in (ledger.get("chars") or {}).items():
        own.add(char.get("name") or key.split("-")[0])
    for key in ((tsm or {}).get("TradeSkillMasterDB") or {}).get("_currentProfile", {}):
        own.add(key.split(" - ")[0])
    # Every account's characters, not just this one's: data can mention alts on
    # another account. Folder names come back as Unicode, but the saved files are
    # read as latin-1, so re-spell them the way they appear in the file text.
    accounts = os.path.dirname(account)
    account_ids = set()
    for acct in os.listdir(accounts):
        acct_path = os.path.join(accounts, acct)
        if not os.path.isdir(acct_path):
            continue
        m = re.fullmatch(r"(\d{5,})#\d+", acct)
        if not m:
            continue  # WTF/Account/SavedVariables is account-wide data, not an account
        account_ids.add(m.group(1))
        for realm_dir in os.listdir(acct_path):
            path = os.path.join(acct_path, realm_dir)
            if os.path.isdir(path) and realm_dir != "SavedVariables":
                for char_dir in os.listdir(path):
                    if os.path.isdir(os.path.join(path, char_dir, "SavedVariables")):
                        own.add(char_dir.replace("-", " ").encode("utf-8").decode("latin-1"))
    own.discard("")
    anon = Anonymizer(own)
    outputs = []
    trim = Trimmer(ids, names, args.keep)

    recipe_lines = "\n".join(
        "  %d %s (%s) -> item %d" % (s, r.get("n", "?"), p, r["out"]) for s, (p, r) in sorted(recipes.items()))
    def common(source):
        # Each file is stamped with its own source's save date: TSM can lag the others.
        stamp = time.strftime("%Y-%m-%d", time.localtime(os.path.getmtime(source)))
        return ("Generated by tools/snapshot-samples.py from data saved %s. Do not edit by hand.\n"
                "Trimmed to the sample recipes below and their reagents. Names are anonymized.\n"
                "Sample recipes (spell ID, name, profession, crafted item):\n%s\n" % (stamp, recipe_lines))

    # ---- Auctionator
    sample_prices = {k: v for k, v in prices.items() if item_id(k) in item_ids}
    auc_out = [
        ("AUCTIONATOR_SAVEDVARS", auctionator.get("AUCTIONATOR_SAVEDVARS")),
        ("AUCTIONATOR_PRICE_DATABASE_DECODED", {"__dbversion": price_db.get("__dbversion"),
                                                main_realm: sample_prices}),
        ("AUCTIONATOR_VENDOR_PRICE_CACHE", {k: v for k, v in (auctionator.get("AUCTIONATOR_VENDOR_PRICE_CACHE") or {}).items()
                                            if item_id(k) in item_ids}),
        ("AUCTIONATOR_POSTING_HISTORY", {k: v for k, v in (auctionator.get("AUCTIONATOR_POSTING_HISTORY") or {}).items()
                                         if item_id(k) in item_ids}),
        ("AUCTIONATOR_SHOPPING_LISTS", trim.trim(auctionator.get("AUCTIONATOR_SHOPPING_LISTS") or {})),
        ("AUCTIONATOR_CONFIG", trim.trim(auctionator.get("AUCTIONATOR_CONFIG") or {})),
    ]
    outputs.append(("auctionator.sample.lua", render_lua("Auctionator saved variables (WTF/Account/<account>/SavedVariables/Auctionator.lua).\n"
              "Encodings: docs/addons/auctionator.md.\n" + common(os.path.join(sv, "Auctionator.lua")) +
              "AUCTIONATOR_PRICE_DATABASE is CBOR on disk; it is decoded here and renamed *_DECODED.",
              [(k, anon.walk(v)) for k, v in auc_out])))

    # ---- ForeverLedger
    ledger_out = anon.walk(trim.trim(ledger))
    outputs.append(("foreverledger.sample.lua", render_lua("ForeverLedger saved variables (SavedVariables/ForeverLedger.lua).\n"
              "Encodings: docs/addons/foreverledger.md.\n" + common(os.path.join(sv, "ForeverLedger.lua")),
              [("ForeverLedgerDB", ledger_out)])))

    # ---- TSM AppData (the desktop app's market data), when installed
    if appdata is not None:
        raw_blocks, decoded = [], {}
        for b in appdata:
            if b["rows"] is None:
                raw_blocks.append({"kind": b["kind"], "realm": b["realm"], "meta": b["meta"]})
                continue
            fields = b["meta"]["fields"]
            rows = {k: v for k, v in b["rows"].items() if item_id(k) in item_ids}
            raw_blocks.append({"kind": b["kind"], "realm": b["realm"],
                               "meta": {k: v for k, v in b["meta"].items() if k != "fields"},
                               "fields": fields, "rawRows": {k: ",".join(v) for k, v in rows.items()}})
            decoded["%s|%s" % (b["kind"], b["realm"])] = {
                k: {fields[i + 2]: tsm_base32(x) for i, x in enumerate(v)} for k, v in rows.items()}
        outputs.append(("tsm-appdata.sample.lua", render_lua("TSM desktop app market data (Interface/AddOns/TradeSkillMaster_AppHelper/AppData.lua).\n"
                  "Encodings: docs/addons/tsm.md.\n" + common(appdata_path) +
                  "On disk each block is one LoadData(kind, realm, [[return {downloadTime=..., fields={...}, data={{item,v,...},...}}]]) call.\n"
                  "rawRows keep the base-32 values as stored; TSM_APPDATA_DECODED has them as integers.",
                  [("TSM_APPDATA_BLOCKS", {i + 1: b for i, b in enumerate(raw_blocks)}),
                   ("TSM_APPDATA_DECODED", decoded)])))

    # ---- TSM saved variables: the accounting CSVs and the key layout, when installed
    if tsm is not None:
        db = tsm.get("TradeSkillMasterDB") or {}
        csvs, layout = {}, {}
        for key, v in db.items():
            layout[anon.text(key)] = type(v).__name__ if not isinstance(v, dict) else "table(%d)" % len(v)
            if "@internalData@csv" in key and isinstance(v, str):
                lines = v.split("\n")
                if lines[0].split(",")[0] == "itemString":
                    keep = [lines[0]] + [ln for ln in lines[1:] if item_id(ln.split(",")[0]) in item_ids]
                else:
                    keep = lines[:args.keep + 1]  # no item column: a few rows show the shape
                csvs[anon.text(key)] = anon.csv("\n".join(keep), ("otherPlayer",))
        outputs.append(("tsm-savedvars.sample.lua", render_lua("TSM saved variables (SavedVariables/TradeSkillMaster.lua), accounting only.\n"
                  "Encodings: docs/addons/tsm.md.\n" + common(tsm_path) +
                  "Keys are scope@name@section@field: g global, r realm, f faction, s/c character, p profile.\n"
                  "TSMItemInfoDB (an encoded item cache) is left out.",
                  [("TSM_ACCOUNTING_CSV", csvs), ("TSM_DB_KEYS", layout)])))

    # Check every file before writing any, so a leak never lands in the repo.
    failed = [(name, found) for name, body in outputs for found in [anon.leaks(body, account_ids)] if found]
    if failed:
        raise SystemExit("refusing to write anything: %s" % "; ".join(
            "%s still contains %d known name(s)" % (name, len(found)) for name, found in failed))
    for name, body in outputs:
        path = os.path.join(out_dir, name)
        with open(path, "w", encoding="latin-1", newline="\n") as f:
            f.write(body)
        step("wrote %s (%d KB)" % (path, len(body) // 1024))

if __name__ == "__main__":
    main()
