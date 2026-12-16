#!/usr/bin/env python3
"""Build Static/RecipeMap.lua and Static/Cooldowns.lua from the client tables.

RecipeMap.lua: recipe spell ID to the recipe item that teaches it.
Cooldowns.lua: recipe spell ID to its cooldown group and length.

Usage:
  python3 tools/build-recipe-map.py [--cache DIR] [--out FILE] [--cooldowns-out FILE] [--source FILE]

Inputs are pinned in tools/recipe-map-source.json. Downloads go to the cache
directory (default: <system temp>/marginator-recipemap), never into the repo.
Delete the cache to force a fresh download.

Join, confirmed on 2026-12-15 against wago.tools product wowf (WoW Forever),
build 1.60.1.71427:

  ItemXItemEffect (ItemID, ItemEffectID)
    -> ItemEffect (ID, TriggerType, SpellID)
       TriggerType 6 is "on learn": its SpellID is the taught recipe spell.
       The item's TriggerType 0 effect is the generic "learn" use spell
       (for example 402265); its SpellEffect row is Effect 36 with
       EffectTriggerSpell 0, so SpellEffect is not needed for the join.
    -> SkillLineAbility (Spell, SkillLine)
       keeps only spells on a profession skill line.
    -> SkillLine (ID, ParentSkillLineID)
       child lines (2937 Alchemy and so on) map to their parent (171).
  ItemSparse (ID, RequiredSkillRank) gives the skill needed to learn.

  Checked: item 13521 "Recipe: Flask of Supreme Power" has ItemEffect 222857
  (TriggerType 6, SpellID 17637). SkillLineAbility puts 17637 on SkillLine 171.
  ItemSparse gives RequiredSkill 171, RequiredSkillRank 300.

kind and vendor come from wow-classic-items (MIT), joined by recipe item ID:
  a "Requires <faction> - <standing>" tooltip line -> "rep"
  source.category Vendor, or a vendorPrice with no source -> "vendor"
  Rare Drop, Boss Drop, Zone Drop -> "drop"
  Quest -> "quest"
  anything else, or no entry (Forever-only items) -> nil
  vendor: vendorPrice, else source.cost for a Vendor source, in copper.

Cooldowns, from the same build:
  SpellCategories (SpellID, DifficultyID, Category) gives the shared cooldown
    category; group "c<Category>", or "s<SpellID>" when Category is 0 or absent
    or the spell has no CategoryRecoveryTime (the category then locks nothing).
  SpellCooldowns (SpellID, DifficultyID, CategoryRecoveryTime, RecoveryTime),
    in milliseconds; seconds = max of the two / 1000.
  Only DifficultyID 0 rows, only recipe spells on a configured profession,
  only spells with a length above 0.

  Checked: spell 17187 "Transmute: Arcanite" is Category 310,
  CategoryRecoveryTime 169200000 (47h). Spell 25146 "Transmute: Elemental
  Fire" is Category 310 with 600000 (10min). Spell 18560 "Mooncloth" has no
  category and RecoveryTime 342000000 (95h).

Stdlib only. Exits nonzero on any failure or if too few entries come out.
"""

import argparse
import csv
import io
import json
import os
import re
import sys
import tempfile
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
USER_AGENT = "marginator-recipe-map-builder"
LEARN_TRIGGER = "6"
DEAD_NAME = re.compile(r"^(Deprecated|UNUSED)\b|\bOLD$")
DROP_CATEGORIES = {"Rare Drop", "Boss Drop", "Zone Drop"}
REP_LINE = re.compile(r"^Requires .+ - (Neutral|Friendly|Honored|Revered|Exalted)$")


def fail(msg):
    print("build-recipe-map: " + msg, file=sys.stderr)
    sys.exit(1)


def fetch(url, path):
    if os.path.exists(path) and os.path.getsize(path) > 0:
        return path
    print("downloading " + url, file=sys.stderr)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=300) as resp:
            data = resp.read()
    except Exception as err:  # noqa: BLE001
        fail("download failed for %s: %s" % (url, err))
    if not data:
        fail("empty download from " + url)
    tmp = path + ".part"
    with open(tmp, "wb") as fh:
        fh.write(data)
    os.replace(tmp, path)
    return path


def read_csv(path, needed):
    with open(path, newline="", encoding="utf-8") as fh:
        reader = csv.DictReader(io.StringIO(fh.read()))
        missing = [c for c in needed if c not in (reader.fieldnames or [])]
        if missing:
            fail("%s lacks columns %s" % (os.path.basename(path), ", ".join(missing)))
        return list(reader)


def as_int(value):
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def load_tables(source, cache):
    wago = source["wago"]
    tables = {}
    for name in wago["tables"]:
        url = wago["urlTemplate"].format(table=name, build=wago["build"])
        tables[name] = fetch(url, os.path.join(cache, "%s-%s.csv" % (name, wago["build"])))
    return tables


def profession_lines(skill_line_csv, professions):
    """Skill line ID -> top-level profession ID, for profession lines only."""
    rows = read_csv(skill_line_csv, ["ID", "ParentSkillLineID"])
    parent = {r["ID"]: r["ParentSkillLineID"] for r in rows}
    out = {}
    for line_id, parent_id in parent.items():
        top = line_id if parent_id in ("", "0") else parent_id
        if top in professions:
            out[line_id] = int(top)
    return out


def spell_professions(sla_csv, lines):
    """Recipe spell ID -> set of profession IDs (almost always one)."""
    out = {}
    for r in read_csv(sla_csv, ["SkillLine", "Spell"]):
        prof = lines.get(r["SkillLine"])
        spell = as_int(r["Spell"])
        if prof is None or not spell:
            continue
        out.setdefault(spell, set()).add(prof)
    return out


def learned_spells(item_effect_csv, link_csv):
    """Item ID -> set of spell IDs it teaches (TriggerType 6)."""
    effects = {}
    for r in read_csv(item_effect_csv, ["ID", "TriggerType", "SpellID"]):
        if r["TriggerType"] == LEARN_TRIGGER and as_int(r["SpellID"]):
            effects[r["ID"]] = int(r["SpellID"])
    out = {}
    for r in read_csv(link_csv, ["ItemEffectID", "ItemID"]):
        spell = effects.get(r["ItemEffectID"])
        if spell:
            out.setdefault(int(r["ItemID"]), set()).add(spell)
    return out


def item_skills(sparse_csv, wanted):
    """Item ID -> (RequiredSkill, RequiredSkillRank, name), for wanted items only.

    An item with no ItemSparse row is not in this client's item data.
    """
    out = {}
    for r in read_csv(sparse_csv, ["ID", "Display_lang", "RequiredSkill", "RequiredSkillRank"]):
        item = as_int(r["ID"])
        if item in wanted:
            out[item] = (as_int(r["RequiredSkill"]) or 0, as_int(r["RequiredSkillRank"]) or 0,
                         r["Display_lang"])
    return out


def classic_sources(path):
    """Item ID -> (kind, vendor copper) from wow-classic-items."""
    with open(path, encoding="utf-8") as fh:
        items = json.load(fh)
    if not isinstance(items, list):
        fail("wow-classic-items data is not a list")
    out = {}
    for it in items:
        item = it.get("itemId")
        if not isinstance(item, int):
            continue
        src = it.get("source") or {}
        cat = src.get("category")
        vendor = it.get("vendorPrice")
        if vendor is None and cat == "Vendor":
            vendor = src.get("cost")
        if not isinstance(vendor, int) or vendor <= 0:
            vendor = None
        labels = [t.get("label", "") for t in it.get("tooltip") or []]
        if any(REP_LINE.match(label) for label in labels):
            kind = "rep"
        elif cat == "Vendor" or (cat is None and vendor is not None):
            kind = "vendor"
        elif cat in DROP_CATEGORIES:
            kind = "drop"
        elif cat == "Quest":
            kind = "quest"
        else:
            kind = None
        out[item] = (kind, vendor)
    return out


def cooldown_entries(categories_csv, cooldowns_csv, spells):
    """Spell ID -> {"group", "seconds"} for recipe spells with a cooldown."""
    category = {}
    for r in read_csv(categories_csv, ["SpellID", "DifficultyID", "Category"]):
        spell = as_int(r["SpellID"])
        if r["DifficultyID"] == "0" and spell in spells:
            category[spell] = as_int(r["Category"]) or 0
    out = {}
    for r in read_csv(cooldowns_csv, ["SpellID", "DifficultyID", "CategoryRecoveryTime", "RecoveryTime"]):
        spell = as_int(r["SpellID"])
        if r["DifficultyID"] != "0" or spell not in spells:
            continue
        shared = as_int(r["CategoryRecoveryTime"]) or 0
        millis = max(shared, as_int(r["RecoveryTime"]) or 0)
        if millis <= 0:
            continue
        # A category only locks other spells through CategoryRecoveryTime.
        cat = category.get(spell, 0) if shared > 0 else 0
        out[spell] = {
            "group": "c%d" % cat if cat else "s%d" % spell,
            "seconds": millis // 1000,
        }
    return out


def render_cooldowns(entries, source):
    wago = source["wago"]
    lines = [
        "local _, ns = ...",
        "",
        "-- Generated by tools/build-recipe-map.py. Do not edit by hand; rerun the script.",
        "-- Corrections go in Static/CooldownOverrides.lua.",
        "-- Recipe spell ID to its cooldown group and length in seconds. Recipes in one",
        "-- group lock each other: \"c<Category>\" is a shared client category,",
        "-- \"s<SpellID>\" a recipe alone in its group.",
        "-- Sources, read %s:" % source["readDate"],
        "--   Blizzard client tables for WoW Forever (wago.tools product %s, build %s):"
        % (wago["product"], wago["build"]),
        "--   SkillLineAbility, SkillLine, SpellCategories, SpellCooldowns.",
        "--   Game data (c) Blizzard Entertainment.",
        "ns.COOLDOWNS = {",
    ]
    for spell in sorted(entries):
        e = entries[spell]
        lines.append('  [%d] = { group = "%s", seconds = %d },' % (spell, e["group"], e["seconds"]))
    lines.append("}")
    return "\n".join(lines) + "\n"


def lua_value(value):
    if value is None:
        return "nil"
    if isinstance(value, str):
        return '"%s"' % value
    return str(value)


def render(entries, source):
    wago = source["wago"]
    wci = source["classicItems"]
    lines = [
        "local _, ns = ...",
        "",
        "-- Generated by tools/build-recipe-map.py. Do not edit by hand; rerun the script.",
        "-- Recipe spell ID to the recipe item that teaches it, the skill to learn it,",
        "-- the profession's top-level skill line ID, how the item is obtained and its vendor cost.",
        "-- Sources, read %s:" % source["readDate"],
        "--   Blizzard client tables for WoW Forever (wago.tools product %s, build %s):"
        % (wago["product"], wago["build"]),
        "--   %s. Game data (c) Blizzard Entertainment." % ", ".join(wago["tables"]),
        "--   wow-classic-items (%s, MIT)," % wci["repo"],
        "--   commit %s." % wci["commit"],
        "-- kind: \"vendor\" | \"drop\" | \"quest\" | \"rep\" | nil (unknown, e.g. Forever-only).",
        "-- vendor: Classic vendor cost in copper, or nil.",
        "ns.RECIPE_MAP = {",
    ]
    for spell in sorted(entries):
        e = entries[spell]
        lines.append(
            "  [%d] = { item = %d, skill = %s, profID = %d, kind = %s, vendor = %s },"
            % (spell, e["item"], lua_value(e["skill"]), e["profID"], lua_value(e["kind"]),
               lua_value(e["vendor"]))
        )
    lines.append("}")
    return "\n".join(lines) + "\n"


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--source", default=os.path.join(HERE, "recipe-map-source.json"))
    ap.add_argument("--cache", default=os.path.join(tempfile.gettempdir(), "marginator-recipemap"))
    ap.add_argument("--out", default=os.path.join(REPO, "Static", "RecipeMap.lua"))
    ap.add_argument("--cooldowns-out", default=os.path.join(REPO, "Static", "Cooldowns.lua"))
    args = ap.parse_args()

    with open(args.source, encoding="utf-8") as fh:
        source = json.load(fh)
    os.makedirs(args.cache, exist_ok=True)

    tables = load_tables(source, args.cache)
    wci = source["classicItems"]
    wci_path = fetch(wci["url"], os.path.join(args.cache, "wow-classic-items-%s.json" % wci["commit"][:12]))

    lines = profession_lines(tables["SkillLine"], set(source["professions"]))
    spell_prof = spell_professions(tables["SkillLineAbility"], lines)
    teaches = learned_spells(tables["ItemEffect"], tables["ItemXItemEffect"])

    # Spell -> candidate items. Several items can teach one spell (faction
    # copies, reissued Forever items, deprecated leftovers). See pick_order.
    candidates = {}
    for item, spells in teaches.items():
        for spell in spells:
            if spell in spell_prof:
                candidates.setdefault(spell, []).append(item)
    if not candidates:
        fail("no recipe items found; the join is broken")

    skills = item_skills(tables["ItemSparse"], {i for items in candidates.values() for i in items})
    classic = classic_sources(wci_path)

    entries = {}
    shared = 0
    mismatched = []
    def pick_order(item):
        # Prefer, in order: an item this client has (ItemSparse row) whose
        # name is not marked dead, one with a Classic vendor cost, one with a
        # known source kind, then the lowest item ID so output is stable.
        sparse = skills.get(item)
        kind, vendor = classic.get(item, (None, None))
        return (
            sparse is None,
            sparse is not None and bool(DEAD_NAME.search(sparse[2])),
            vendor is None,
            kind is None,
            item,
        )

    for spell, items in candidates.items():
        items.sort(key=pick_order)
        if len(items) > 1:
            shared += 1
        item = items[0]
        req_skill, rank, _ = skills.get(item, (0, 0, ""))
        req_prof = lines.get(str(req_skill)) if req_skill else None
        profs = spell_prof[spell]
        if req_prof in profs:
            prof = req_prof
        else:
            # The item names none of this spell's professions; take the lowest ID.
            prof = min(profs)
            if len(profs) > 1 or req_skill:
                mismatched.append((spell, item, req_skill, sorted(profs)))
        kind, vendor = classic.get(item, (None, None))
        entries[spell] = {
            "item": item,
            "skill": rank if rank > 0 else None,
            "profID": prof,
            "kind": kind,
            "vendor": vendor,
        }

    count = len(entries)
    minimum = int(source.get("minEntries", 500))
    print("entries: %d (spells taught by more than one item: %d)" % (count, shared), file=sys.stderr)
    for spell, item, req_skill, profs in mismatched:
        print("warning: spell %d (item %d, requires skill %d) is on professions %s"
              % (spell, item, req_skill, profs), file=sys.stderr)
    if count < minimum:
        fail("only %d entries, expected at least %d" % (count, minimum))

    cooldowns = cooldown_entries(tables["SpellCategories"], tables["SpellCooldowns"], set(spell_prof))
    print("cooldowns: %d" % len(cooldowns), file=sys.stderr)
    if cooldowns.get(17187) != {"group": "c310", "seconds": 169200}:
        fail("spell 17187 (Transmute: Arcanite) should be c310 for 169200s, got %s" % cooldowns.get(17187))

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(render(entries, source))
    print("wrote " + args.out, file=sys.stderr)
    os.makedirs(os.path.dirname(args.cooldowns_out), exist_ok=True)
    with open(args.cooldowns_out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(render_cooldowns(cooldowns, source))
    print("wrote " + args.cooldowns_out, file=sys.stderr)


if __name__ == "__main__":
    main()
