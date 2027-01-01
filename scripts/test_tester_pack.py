"""The short practice packet must stay separate from release work and workshop invitations."""
from collections import Counter
from html import unescape
from io import BytesIO
from pathlib import Path
import re
from urllib.parse import quote
import unittest
from zipfile import ZipFile

from pilot import tester_pack as kit
from pilot import owner_packet as owner
from test_community_material import Inventory


class TestMove(unittest.TestCase):
    def test_three_read_only_examples_in_a_reproducible_packet(self):
        paper = b"fictional exercise only"
        packed = kit.package(paper)
        self.assertEqual(packed, kit.package(paper))
        with ZipFile(BytesIO(packed)) as z:
            self.assertEqual(z.namelist(), [kit.INTRO, kit.PHONE, kit.PAPER])
            self.assertIsNone(z.testzip())
            self.assertFalse(z.comment)
            for file, data in [(kit.INTRO, kit.plain().encode()), (kit.PHONE, kit.phone().encode()), (kit.PAPER, paper)]:
                self.assertEqual(data, z.read(file))
                self.assertEqual(Path(file).name, file)
                self.assertEqual(z.getinfo(file).external_attr >> 16, 0o100644)

    def test_changed_paper_extra_file_or_swapped_packet_is_rejected(self):
        paper = b"fictional exercise only"
        expected = kit.package(paper)
        owner.check_tester({owner.SCANS: paper, owner.TESTER: expected})
        more = BytesIO(expected)
        with ZipFile(more, "a") as z:
            z.writestr("notes.txt", b"invented observations")
        for value in [kit.package(b"other"), expected + b"notes", more.getvalue(),
                      owner.facilitator.review_file(paper, b"large")]:
            with self.assertRaisesRegex(ValueError, "test move ZIP"):
                owner.check_tester({owner.SCANS: paper, owner.TESTER: value})

    def test_no_channels_or_volunteer_data(self):
        page = Inventory()
        page.feed(kit.phone())
        page.close()
        self.assertFalse(page.disallowed)
        self.assertFalse(set(page.tags) & {"script", "iframe", "object", "embed", "input", "textarea", "button",
                                          "video", "audio", "source", "link", "img", "form", "canvas", "base"})
        self.assertIn("default-src 'none'", kit.phone())
        self.assertIn("telephone=no", kit.phone())
        for copy in [kit.phone(), kit.plain()]:
            self.assertNotRegex(copy.lower(), r"(?:https?:|tel:|mailto:|@import|url\(|@utc|testflight|app review|"
                                              r"outreach|solid ground|release notes|source code|publisher|\.swift)")
        self.assertEqual(page.links, Counter({**{"#" + t[0]: 1 for t in kit.TASKS},
                                              "#after": len(kit.TASKS), "#tasks": 1, quote(kit.PAPER): 1}))

    def test_each_goal_can_be_tried_before_revealing_its_hint_or_answer(self):
        html = kit.phone()
        ids = re.findall(r' id="([^"]+)"', html)
        self.assertEqual(len(ids), len(set(ids)))
        self.assertTrue(set(re.findall(r'href="#([^"]+)"', html)).issubset(ids))
        self.assertTrue(set(re.findall(r'aria-labelledby="([^"]+)"', html)).issubset(ids))
        spoken = re.findall(r'<summary aria-label="([^"]+)">', html)
        self.assertEqual(len(kit.TASKS), 8)
        self.assertEqual(len(set(spoken)), 16)
        self.assertEqual(html.count("<details>"), 16)
        for tag, name, kind, goal, hint, result in kit.TASKS:
            body = unescape(html.split(f'<article id="{tag}"')[1].split("</article>")[0])
            sections = [body.index(s) for s in [kind, name, goal, "<details>", hint, result, "Finish or stop"]]
            self.assertEqual(sections, sorted(sections))
            self.assertIn("Show a hint · " + name, body)
            self.assertIn("Check the result · " + name, body)
            self.assertLess(kit.plain().index(goal), kit.plain().index("\nHints\n"))
            self.assertLess(kit.plain().index(hint), kit.plain().index("\nCheck your result\n"))

    def test_the_same_cases_and_stop_conditions_work_without_the_page(self):
        words = Inventory()
        words.feed(kit.phone())
        for value in [kit.plain(), " ".join(words.body)]:
            for text in [kit.STOP, *kit.SETUP, *kit.CLOSE, kit.PAPER_NOTE, *[t for row in kit.TASKS for t in row[1:]]]:
                self.assertIn(text, value)
            for word in ["2 Chairs, 4 Platos and 3 Lamps", "JPEG and HEIC", "Scan with RoomPlan",
                         "2 chairs and 16 boxes", "4 chairs and 18 boxes", "price stays $850",
                         "$240 request is unpaid", "$100 payment", "four pieces across two lines",
                         "does not stop household sync", "no app or invitation", "Do not search the store for Homer",
                         "Never send a completed sheet"]:
                self.assertIn(word, value)
            self.assertNotIn("$1,040", value)
            self.assertLess(value.index(kit.STOP), value.index("Test the readers"))

    def test_pending_tasks_put_the_stop_before_the_hint(self):
        tasks = {row[0]: row for row in kit.TASKS}
        _, _, _, chair, preview, checked = tasks["preview"]
        _, _, _, carton, steps, result = tasks["carton"]
        self.assertIn("Stop before entering a password or saving a file", chair)
        self.assertIn("Select moving lines only", preview)
        self.assertIn("both name switches are off", checked)
        self.assertIn("Never tap", carton)
        self.assertIn("Collect several before saving", carton)
        self.assertIn("Never choose Record", carton)
        self.assertLess(steps.index("Collect several before"), steps.index("Start label camera"))
        self.assertIn("Discard list", steps)
        self.assertIn("still waiting for delivery", result)
        for prompt in ["Start label camera", "Select moving lines only"]:
            self.assertNotIn(prompt, kit.plain().split("\nHints\n")[0])
        note = (owner.ROOT / "docs/release/README.md").read_text()
        self.assertIn("one ordinary chair", note)
        self.assertIn("Keep all other labels out", note)
        self.assertIn("eight tasks", note)

    def test_reviewer_notes_cover_the_same_actions(self):
        notes = (owner.ROOT / "docs/release/app-review-en-US.txt").read_text()
        for name in ["Run sample check", "Get a quick estimate", "Add to belongings", "Scan with RoomPlan",
                     "Bring in a list", "Type from this page", "Review PDF", "View saved copy",
                     "Scan the mover’s list", "Review lines", "Review what’s moving", "Back to list",
                     "Collect several before saving", "Add by printed number"]:
            self.assertIn(name, notes)
            self.assertIn(name, kit.plain())


if __name__ == "__main__":
    unittest.main()
