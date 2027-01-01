"""Deliberately break small copies of the acceptance plan and index."""

from pathlib import Path
import runpy
import unittest


validate = runpy.run_path(str(Path(__file__).with_name("check-acceptance.py")))["validate"]
PLAN = """
# Test move
## Pickup?
| ID | Outcome | Adverse case |
| --- | --- | --- |
| B1 | Access confirmed. | Lobby locked. |
| B2 | Compare remaining time. | Missing duration. |
### Handoff · B3
| B3 | Inspect the letter. | No records. |
"""
CHECK = "[check-handoffs.py](../../scripts/check-handoffs.py)"
INDEX = f"""
- [B1–3 · A move](#a-move)
## A move
| [B1–2](../product/seattle-release-bars.md#pickup) Pickup? | {CHECK} | Ask about timing. |
| [B3](../product/seattle-release-bars.md#handoff--b3) Handoff | {CHECK} | Try a paper letter. |
"""


class Acceptance(unittest.TestCase):
    def test_requirement_and_checks_from_the_same_section(self):
        cases, count = validate(PLAN, INDEX)
        self.assertEqual(count, 2)
        self.assertEqual(list(cases), [1, 2, 3])
        self.assertEqual(cases[2], ("Pickup?", "Compare remaining time.", "Missing duration.",
                                    ["scripts/check-handoffs.py"], "Ask about timing."))
        self.assertEqual(cases[3][-1], "Try a paper letter.")

    def test_changed_plan(self):
        for old, new in [("B2", "B1"), ("B2", "B4"), ("B2", ""),
                         ("· B3", "· B4"), ("No records.", ""), ("Pickup?", "Arrival?")]:
            with self.subTest(old=old, new=new), self.assertRaises(ValueError):
                validate(PLAN.replace(old, new, 1), INDEX)

    def test_changed_index(self):
        for old, new in [
            ("B1–3", "B1–4"), ("#a-move", "#here"), ("#pickup", "#handoff--b3"),
            ("[B1–2]", "[B2]"), ("Try a paper letter.", ""), ("| [B3]", "text"),
            (CHECK, ""), (CHECK, f"{CHECK}, {CHECK}"), (CHECK, CHECK.replace("handoffs", "absent")),
            (CHECK, CHECK.replace("handoffs", "calendar", 1)),
            (CHECK, CHECK.replace("scripts/", "kit/../scripts/")),
            (CHECK, "[README.md](../../README.md)"), (CHECK, "[External](https://example.org/)"),
        ]:
            with self.subTest(old=old, new=new), self.assertRaises(ValueError):
                validate(PLAN, INDEX.replace(old, new, 1))

    def test_row_order_matters(self):
        first, second = INDEX.strip().splitlines()[-2:]
        with self.assertRaises(ValueError):
            validate(PLAN, INDEX.replace(first, second))
        with self.assertRaises(ValueError):
            validate(PLAN, INDEX.replace(first + "\n" + second, second + "\n" + first))
        with self.assertRaises(ValueError):
            validate(PLAN, INDEX + first)


if __name__ == "__main__":
    unittest.main()
