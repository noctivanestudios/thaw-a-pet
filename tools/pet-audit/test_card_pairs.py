"""Run with the Creative Python environment from this directory."""
import unittest
from unittest.mock import patch

import numpy as np

import card_pairs


class CardPairsTest(unittest.TestCase):
    def setUp(self):
        a = np.zeros((64, 64), dtype=bool)
        a[:32] = True
        b = np.flip(a, axis=0)
        white = np.ones((64, 64, 3), dtype=np.float32)
        self.front = (a, white * a[:, :, None])
        self.back = (b, white * b[:, :, None])
        self.black = (a, np.zeros_like(white))

    def test_shape_and_color_are_independent(self):
        compare = card_pairs.compare
        self.assertEqual(compare(self.front, self.front), dict(iou=1, rgb=0, gray16=0))
        self.assertEqual(compare(self.front, self.black)["iou"], 1)
        self.assertEqual(compare(self.front, self.black)["rgb"], 1)
        self.assertEqual(compare(self.front, self.back)["iou"], 0)
        self.assertEqual(compare(self.front, self.back), compare(self.back, self.front))

    def test_missing_or_duplicate_roster_fails(self):
        for ids in ([], ["a"], ["b", "b"], ["a", "../b"]):
            with self.assertRaises(ValueError):
                card_pairs.roster({"species": [{"id": k} for k in ids]})

    def test_cross_stage_matches_exclude_same_animal(self):
        from pathlib import Path

        mapping = {"base": {"a": self.front, "b": self.black},
                   "max": {"a": self.black, "b": self.back}}

        def read(path):
            stage, name, _ = path.parts
            return mapping[stage][name]

        with patch.object(card_pairs, "load_card", read), patch.object(Path, "read_bytes", return_value=b""):
            out = card_pairs.review(["a", "b"], Path("base"), Path("max"), 2)
        self.assertEqual([out[k]["count"] for k in mapping], [1, 1])
        self.assertEqual(out["mixed"]["count"], 2)
        self.assertEqual(out["evolution"]["count"], 2)
        self.assertEqual(out["evolution"]["identical"], 0)
        self.assertEqual(out["mixed"]["identical"], 1)
        row = out["mixed"]["color"][0]
        self.assertEqual((row["left"], row["right"]), ("b", "a"))


if __name__ == "__main__":
    unittest.main()
