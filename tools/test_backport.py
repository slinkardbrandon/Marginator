"""Tests for tools/backport-auctions.py.

Run from the repo root: python3 -I -B -m unittest discover -s tools -p "test_*.py"
CI does not run these.
"""

import importlib.util
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("backport_auctions", os.path.join(HERE, "backport-auctions.py"))
backport = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(backport)

DAY = 86400
NOW = 1798700000


def warn(_):
    pass


class SerializerTest(unittest.TestCase):
    def round_trip(self, value):
        text = backport.render_saved_variables({"MarginatorDB": value, "Other": 5})
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "Marginator.lua")
            with open(path, "w", encoding="latin-1", newline="\n") as f:
                f.write(text)
            return backport.read_saved_variables(path)

    def test_round_trip(self):
        value = {
            "text": 'quote " backslash \\ newline \n tab \t bell \a high \xe9 nul \x00 then 7',
            "int": 1798700000,
            "negative": -42,
            "float": 0.1,
            "whole float": 5.0,
            "tiny": 1e-12,
            "flags": {True: False, False: True},
            "empty": {},
            "list": {1: "a", 2: {"nested": [1, 2]}, 3: 3},
            1.5: "float key",
            7: "int key",
            "and": "keyword key",
        }
        expected = dict(value)
        expected["list"] = {1: "a", 2: {"nested": {1: 1, 2: 2}}, 3: 3}
        got = self.round_trip(value)
        self.assertEqual(got["MarginatorDB"], expected)
        self.assertEqual(got["Other"], 5)
        self.assertIsInstance(got["MarginatorDB"]["whole float"], float)
        self.assertIsInstance(got["MarginatorDB"]["int"], int)


class DedupeTest(unittest.TestCase):
    def test_identical_rows_across_accounts_collapse(self):
        row = {"itemString": "i:13510", "quantity": "1", "price": "500", "player": "Mrs Poppy", "time": "100"}
        other = dict(row, time="200")
        merged = backport.merge_across_accounts([[row, other], [dict(row)]])
        self.assertEqual(sorted(r["time"] for r in merged), ["100", "200"])

    def test_two_real_sales_in_one_account_are_both_kept(self):
        row = {"itemString": "i:13510", "quantity": "1", "price": "500", "player": "Mrs Poppy", "time": "100"}
        merged = backport.merge_across_accounts([[row, dict(row)], [dict(row)]])
        self.assertEqual(len(merged), 2)

    def sale(self, at, units, gross, item=13510):
        return ("Mrs-", {"at": at, "kind": "sale", "itemID": item, "units": units, "gross": gross,
                         "source": "backport"})

    def test_ledger_and_tsm_sale_of_the_same_units_are_one_keeping_ledger_money(self):
        ledger = [self.sale(NOW, 5, 5000)]
        tsm = [self.sale(NOW - DAY + 10, 5, 4900)]
        sales, both = backport.dedupe_sales(ledger, tsm)
        self.assertEqual(both, 1)
        self.assertEqual([e["gross"] for _, e in sales], [5000])

    def test_per_item_the_source_with_more_units_wins(self):
        # The rows never line up: the ledger has one row per mail, TSM merges stacks.
        ledger = [self.sale(NOW, 2, 200), self.sale(NOW + 20, 3, 300), self.sale(NOW, 9, 900, item=13511)]
        tsm = [self.sale(NOW - 3 * DAY, 20, 2000), self.sale(NOW, 4, 400, item=13511)]
        sales, both = backport.dedupe_sales(ledger, tsm)
        self.assertEqual(both, 2)
        self.assertEqual(sorted((e["itemID"], e["units"]) for _, e in sales), [(13510, 20), (13511, 9)])

    def test_another_character_never_dedupes(self):
        ledger = [self.sale(NOW, 2, 200)]
        tsm = [("Slynk-", dict(self.sale(NOW, 2, 190)[1]))]
        sales, both = backport.dedupe_sales(ledger, tsm)
        self.assertEqual(both, 0)
        self.assertEqual(len(sales), 2)


class CharacterTest(unittest.TestCase):
    def test_first_word_and_exact_names_map_to_one_key(self):
        chars = backport.CharacterMap(["Mrs-", "Slynk Banker-PvP"], {"Mrs Poppy", "Slynk Banker"}, warn)
        self.assertEqual(chars.key_for("Mrs Poppy", "PvP"), "Mrs-")
        self.assertEqual(chars.key_for("Slynk Banker"), "Slynk Banker-PvP")
        self.assertIsNone(chars.key_for("Ulfar Grimm"))

    def test_a_key_two_characters_match_is_skipped(self):
        chars = backport.CharacterMap(["Poppy-", "Mrs-"], {"Poppy Fizzlebolt", "Poppy Cinderbloom", "Mrs Poppy"},
                                      warn)
        self.assertIsNone(chars.key_for("Poppy Fizzlebolt"))
        self.assertEqual(chars.key_for("Mrs Poppy"), "Mrs-")
        self.assertIn("Poppy-", chars.ambiguous)

    def test_full_name_keys_keep_two_poppys_apart(self):
        chars = backport.CharacterMap(["Poppy Fizzlebolt-", "Poppy Cinderbloom-"],
                                      {"Poppy Fizzlebolt", "Poppy Cinderbloom"}, warn)
        self.assertEqual(chars.key_for("Poppy Fizzlebolt"), "Poppy Fizzlebolt-")
        self.assertEqual(chars.key_for("Poppy Cinderbloom"), "Poppy Cinderbloom-")
        self.assertEqual(chars.ambiguous, set())


class MergeTest(unittest.TestCase):
    def test_posts_precede_closes_and_only_older_than_live_events_are_written(self):
        live = {"at": NOW - DAY, "kind": "post", "itemID": 13510, "units": 5, "source": "live"}
        existing = {"events": {1: {"at": NOW - 5 * DAY, "kind": "sale", "itemID": 13510, "units": 1,
                                   "source": "backport"}, 2: live}}
        closes = [
            {"at": NOW - 2 * DAY, "kind": "sale", "itemID": 13510, "units": 3, "price": 100, "_deposit": 9,
             "source": "backport"},
            {"at": NOW - DAY + 60, "kind": "cancel", "itemID": 13510, "units": 2, "source": "backport"},
            {"at": NOW - 30 * DAY, "kind": "expire", "itemID": 13510, "units": 2, "source": "backport"},
        ]
        events = backport.merge_log(existing, closes, NOW)["events"]
        self.assertEqual([(e["kind"], e["source"]) for e in events],
                         [("post", "backport"), ("sale", "backport"), ("post", "live")])
        post = events[0]
        self.assertEqual(post["at"], NOW - 2 * DAY - 7200)
        self.assertEqual(post["duration"], 7200)
        self.assertEqual(post["deposit"], 9)
        self.assertEqual(post["units"], 3)
        self.assertNotIn("_deposit", events[1])


if __name__ == "__main__":
    unittest.main()
