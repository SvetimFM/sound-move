"""Check release preparation using artificial records. No upload, network or signing."""
from contextlib import redirect_stderr, redirect_stdout
from copy import deepcopy
from datetime import date, timedelta
from io import StringIO
import json
from pathlib import Path
import plistlib
import re
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from pilot import pages
from pilot import check_release as gate


def fields():
    # Values exist only in memory. Never use this as an actual publisher.
    return dict({key: "Fictional review for tests" for key in pages.FIELDS},
                publisher="Desk & Drawer <Unit>", effective="2026-01-01",
                contact="questions+test@local-fake.edu",
                policyURL="https://local-fake.edu/privacy", supportURL="https://local-fake.edu/help")


class PagesTests(unittest.TestCase):
    def test_template_cannot_appear_as_reviewed_or_collect_data(self):
        owner = pages.load_owner()
        self.assertEqual(set(pages.omissions(owner)), set(pages.FIELDS))
        with self.assertRaises(ValueError):
            pages.pages(owner, approved=True)
        for filename, text in pages.pages(owner).items():
            self.assertIn("Private review copy", text)
            self.assertIn("noindex,nofollow", text)
            self.assertIn("Owner review needed", text)
            self.assertIn("default-src 'none'", text)
            self.assertNotRegex(text.lower(), r"<(?:script|img|iframe|form|link)[ >]|mailto:")
            other = "policy.html" if filename == "support.html" else "support.html"
            self.assertIn(f'href="{other}"', text)
            ids = re.findall(' id="([^"]+)"', text)
            self.assertEqual(len(set(ids)), len(ids))
            self.assertLessEqual(set(re.findall('href="#([^"]+)"', text)), set(ids))

    def test_html_escaping_and_approved_destinations(self):
        owner = fields()
        owner["operations"] = 'Quoted "<script>bad()</script>"'
        result = pages.pages(owner, approved=True)
        for name, text in result.items():
            self.assertNotIn("Owner review needed", text)
            self.assertNotIn("Private review copy", text)
            self.assertIn("Desk &amp; Drawer &lt;Unit&gt;", text)
            self.assertIn('href="mailto:questions+test@local-fake.edu"', text)
            self.assertNotIn("<script>", text)
            self.assertIn(owner["supportURL" if name == "policy.html" else "policyURL"], text)
        self.assertIn("&lt;script&gt;", result["policy.html"])

    def test_no_missing_fields_or_hidden_metadata(self):
        for key in fields():
            with self.subTest(key=key), self.assertRaises(ValueError):
                pages.pages(fields() | {key: None}, approved=True)
        with self.assertRaises(ValueError):
            pages.pages(fields() | {"internalOnly": "secret"})
        for key, value in [("contact", "owner@example.org"), ("contact", "x@real.net?body=keep"),
                           ("contact", "no..reply@local-fake.edu"), ("contact", "you\r@local-fake.edu"),
                           ("contactDetails", "pending approval"), ("supportURL", fields()["policyURL"] + "/"),
                           ("effective", "2026-02-30"), ("effective", "20260630")]:
            with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                pages.pages(fields() | {key: value}, approved=True)

    def test_public_destinations_only(self):
        self.assertTrue(pages.public_url(fields()["supportURL"]))
        for value in [None, False, 2, "https://", "https://[bad]/", "javascript:run()",
                      "https://foo.example.net/page", "http://a.net/page", "https://a.local/",
                      "https://127.0.0.1/private", "https://cloud.dev:443/p", "https://n@cloud.dev/p",
                      "https://cloud.dev/../p", "https://cloud.dev/%2F", "https://cloud.dev//p",
                      "https://cloud.dev/#x", "https://cloud.dev/path?", "https://cloud.dev/?id=4",
                      "https://xn--cloud.dev/", " https://cloud.dev/p", "https://a-b.c/\n"]:
            self.assertFalse(pages.public_url(value), value)

    def test_files_are_checked_before_replacing_either_page(self):
        with TemporaryDirectory() as tmp:
            out = Path(tmp)
            support = out / "support.html"
            support.write_text("old")
            with self.assertRaises(ValueError):
                pages.write(out)
            self.assertEqual(support.read_text(), "old")
            self.assertFalse((out / "policy.html").exists())
            support.unlink()
            support.symlink_to("absent")
            with self.assertRaises(ValueError):
                pages.write(out)
            support.unlink()
            pages.write(out)
            pages.write(out)
            self.assertEqual(support.read_text(), pages.pages(pages.load_owner())["support.html"])


class ReleasePreparationTests(unittest.TestCase):
    def test_current_source_and_listing(self):
        self.assertEqual(set(gate.source()[0]), {"team", "version", "build"})
        with redirect_stdout(StringIO()) as output:
            self.assertEqual(gate.main([]), 0)
        self.assertIn("Distribution remains unverified", output.getvalue())

    def test_the_named_provider_is_the_one_a_request_reaches(self):
        spare = '\nexport const other: RouterConfig = {\n  a: [{ adapter: "anthropic", model: "x" }],\n};'
        head = "export const defaultRouterConfig: RouterConfig = {\n"
        self.assertEqual(gate.live_providers(head + '  a: [adaption("m"), adaption("n")],\n};' + spare), {"adaption"})
        self.assertEqual(gate.live_providers(head + '  a: [adaption("m"), { adapter: "openai", model: "n" }],\n};'),
                         {"adaption", "openai"})
        with self.assertRaises(ValueError):
            gate.live_providers(spare)

    def test_the_public_name_is_not_the_helpers(self):
        data = json.loads(gate.STORE.read_text())
        gate.metadata(data)
        for name in ("Homer Move Planner", "Homer in Sound Move"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                gate.metadata(data | {"name": name})

    def test_app_review_notes_use_byte_limit_and_no_developer_instructions(self):
        notes = gate.NOTES.read_bytes().decode("utf-8")
        left = 4000 - len(notes.encode("utf-8"))
        gate.reviewer_notes(notes + "a" * left)
        for bad in [notes + "a" * left + "é", notes + "\n--homer-practice-roomphoto", notes + " developer token",
                    notes + " user@address", notes + "\u202e", notes.replace("RoomPlan", "scanner"),
                    notes.replace("Rooms & inventory", "Belongings"), notes.replace("Scan one page", "Open"),
                    notes.replace("Scan the mover’s list", "Scan"), notes.replace("Check offer quantities", "Select"),
                    notes.replace("Save the comparison separately", "Done"),
                    notes.replace("Take a list to a computer", "Export"),
                    notes.replace("Review what’s moving", "No review"), notes.replace("Back to list", "Return"),
                    notes.replace("Scan document pages", "Scan pages"), notes.replace("View saved copy", "View"), ""]:
            with self.subTest(last=bad[-10:]), self.assertRaises(ValueError):
                gate.reviewer_notes(bad)

    def test_beta_rehearsal_keeps_example_limits_and_the_file_stop(self):
        text = json.loads(gate.STORE.read_text())["whatToTest"]
        for phrase in ("Check scanning on this device", "Run sample check",
                       "do not test the live camera or LiDAR", "can still sync with iCloud",
                       "Review what’s moving", "Back to list", "Select moving lines only",
                       "Stop before saving a file"):
            self.assertIn(phrase, text)
        self.assertLess(text.index("Run sample check"), text.index("1. Choose Quick picks"))

    def test_character_limits_and_keyword_bytes(self):
        data = json.loads(gate.STORE.read_text())
        gate.metadata(data | {"keywords": "é" * 50})
        for name, value in [("keywords", "é" * 51), ("keywords", "box,Box"), ("keywords", "Go"),
                            ("name", "Homer" * 7), ("subtitle", "Guaranteed mover identity"),
                            ("description", "Choose <TODO>"), ("promotionalText", "a" * 171)]:
            with self.subTest(name=name), self.assertRaises(ValueError):
                gate.metadata(data | {name: value})

    def test_escaped_xcconfig_and_actual_info_keys(self):
        info = plistlib.loads((gate.ROOT / "ios/Homer/Info.plist").read_bytes())
        conf = "\n".join(pair[0] + " = " + fields()[k].replace("//", "/$()/") for k, pair in gate.URLS.items())
        self.assertEqual(gate.destinations(conf, info)["policyURL"], fields()["policyURL"])
        for bad in [conf.replace("/$()/", "//"), conf.replace("/help", "/privacy"), conf + "\n" + conf,
                    conf.replace("/privacy", "/privacy?key=x"), ""]:
            with self.assertRaises(ValueError):
                gate.destinations(bad, info)
        with self.assertRaises(ValueError):
            gate.destinations(conf, info | {"HomerSupportURL": "$(OTHER)"})

    def test_source_is_never_proof_of_distribution(self):
        for args in [["--distribution"], ["--sheet"], ["--publisher", "unused"]]:
            with self.subTest(args=args), redirect_stderr(StringIO()) as err, redirect_stdout(StringIO()) as out:
                self.assertEqual(gate.main(args), 1)
                self.assertIn("HOLD", err.getvalue())
                self.assertEqual(out.getvalue(), "")

    def test_application_and_extension_entitlements(self):
        team = "LOCAL"
        restricted = {
            "aps-environment": "production",
            "com.apple.developer.icloud-container-environment": "Production",
            "com.apple.developer.icloud-container-identifiers": ["iCloud.fm.svetim.homer"],
            "com.apple.developer.icloud-services": ["CloudKit"],
            "com.apple.developer.devicecheck.appattest-environment": "production",
        }
        for product in [gate.APP, gate.SHARE]:
            ent = {"application-identifier": team + "." + product, "com.apple.developer.team-identifier": team,
                   "com.apple.security.application-groups": ["group.fm.svetim.homer"]}
            if product == gate.APP:
                ent.update(restricted)
            gate.signed_permissions(ent, product, team)
            for key in [*ent, "get-task-allow", *restricted]:
                replacement = ({"get-task-allow": True} | restricted if product == gate.SHARE else
                               {"get-task-allow": True}).get(key, "development")
                with self.subTest(key=key), self.assertRaises(ValueError):
                    gate.signed_permissions(ent | {key: replacement}, product, team)

    def test_configured_urls_must_ship_with_correct_build_on_both_device_families(self):
        expected = dict(version="1.2", build="2")
        info = dict(CFBundleIdentifier=gate.APP, CFBundleVersion="2", CFBundleShortVersionString="1.2",
                    UIDeviceFamily=[1, 2], DTPlatformName="iphoneos", CFBundleSupportedPlatforms=["iPhoneOS"],
                    HomerPrivacyPolicyURL=fields()["policyURL"], HomerSupportURL=fields()["supportURL"])
        gate.bundle_info(info, gate.APP, expected, fields())
        for key, value in [("UIDeviceFamily", [1]), ("DTPlatformName", "iphonesimulator"),
                           ("CFBundleVersion", "3"), ("HomerSupportURL", ""), ("HomerPrivacyPolicyURL", None),
                           ("CFBundleIdentifier", gate.APP + ".rehearsal")]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                gate.bundle_info(info | {key: value}, gate.APP, expected, fields())
        with self.assertRaises(ValueError):
            gate.bundle_info(info | {"CFBundleIdentifier": gate.SHARE}, gate.SHARE, expected, fields())


    def test_listing_check_and_private_reader_reject_the_same_conflict(self):
        from pilot import owner_book

        with TemporaryDirectory() as tmp:
            listing = Path(tmp) / "text.json"
            listing.write_text('{"subtitle":"Unreviewed",' + gate.STORE.read_text().strip()[1:])
            with patch.object(gate, "STORE", listing):
                for read in [gate.source, owner_book.listing]:
                    with self.subTest(read=read.__name__), self.assertRaisesRegex(ValueError, "Repeated field"):
                        read()

    def test_conflicting_publisher_fields_never_render_or_disclose_details(self):
        with TemporaryDirectory() as tmp:
            owner = Path(tmp) / "publisher.json"
            owner.write_text('{"cont\\u0061ct":"old@local-fake.edu",' + json.dumps(fields())[1:])
            target = Path(tmp) / "pages"
            with self.assertRaisesRegex(ValueError, "Repeated field") as caught:
                pages.write(target, owner, approved=True)
            self.assertNotIn("local-fake", str(caught.exception))
            self.assertFalse(target.exists())

    def test_release_sheet_includes_real_interruptions_and_backup_review(self):
        for phrase in ["Signed Homer", "camera stops", "switcher", "two independent iPad windows"]:
            self.assertIn(phrase, gate.GATES["interruption"])
        for phrase in ["Signed Homer", "LiDAR iPhone", "LiDAR iPad", "unsupported phone", "tape"]:
            self.assertIn(phrase, gate.GATES["room"])
        self.assertIn("backup", gate.GATES["household"])
        self.assertIn("restore", gate.GATES["household"])

    def test_failed_result_then_passed_result_in_one_check_is_not_approval(self):
        candidate = gate.packet({"version": "1.0", "build": "1"}, "a" * 40, "b" * 64, {"text": "x"})
        tested = deepcopy(candidate)
        for n, row in enumerate(tested["checks"].values(), 1):
            row.update(result="pass", record=f"UT-{n}", reviewedOn=date.today().isoformat())
        raw = json.dumps(tested, separators=(",", ":"))
        invalid = [
            raw.replace('"result":"pass"', '"result":"fail","result":"pass"', 1),
            raw.replace('"interruption":', '"interruption":null,"interruption":', 1),
            raw.replace('"checks":', '"checks":null,"checks":', 1),
            raw.replace('"build":', '"build":"old","build":', 1),
        ]
        with patch.object(gate, "reviewed_inputs", return_value=candidate), TemporaryDirectory() as tmp:
            path = Path(tmp) / "record.json"
            for text in invalid:
                # The old last-field-wins decoder accepted every one.
                self.assertEqual(json.loads(text), tested)
                path.write_text(text)
                with redirect_stderr(StringIO()) as err, redirect_stdout(StringIO()) as out:
                    self.assertEqual(gate.main(["--distribution", "--evidence", str(path)]), 1)
                self.assertIn("HOLD  Repeated field", err.getvalue())
                self.assertNotIn("UT-", err.getvalue())
                self.assertEqual(out.getvalue(), "")
            path.write_text(raw)
            with redirect_stdout(StringIO()):
                self.assertEqual(gate.main(["--distribution", "--evidence", str(path)]), 0)

    def test_release_reader_rejects_invalid_json_and_repeated_screenshot_slot(self):
        for raw in ["NaN", "Infinity", "-Infinity", "[", "[]", "true", "null", "[" * 1500 + "]" * 1500, b"\xff"]:
            with self.assertRaises(ValueError):
                pages.review_json(raw)
        files = {"iphone/01.png": "b" * 64, "ipad/01.png": "d" * 64}
        bad = ('{"iphone/01.png":"' + "a" * 64 + '",' + json.dumps(files)[1:]).encode()
        with patch.object(gate, "command") as cmd:
            cmd.return_value.stdout = bad
            with self.assertRaisesRegex(ValueError, "Repeated field"):
                gate.screenshots(Path("test"))

    def test_even_resource_changes_invalidate_review(self):
        with TemporaryDirectory() as folder:
            base = Path(folder)
            product = base / "A"
            product.write_bytes(b"first")
            before = gate.app_digest(base)
            product.write_bytes(b"other")
            self.assertNotEqual(before, gate.app_digest(base))
            product.write_bytes(b"first")
            self.assertEqual(before, gate.app_digest(base))
            product.rename(base / "B")
            self.assertNotEqual(before, gate.app_digest(base))
            product.symlink_to("B")
            with self.assertRaises(ValueError):
                gate.app_digest(base)

    def test_missing_stale_pending_or_future_reviews_fail(self):
        candidate = gate.packet({"version": "1.0", "build": "1"}, "a" * 40, "b" * 64,
                                pages.pages(fields(), approved=True))
        with self.assertRaises(ValueError):
            gate.evidence(candidate, candidate)
        tested = deepcopy(candidate)
        for index, row in enumerate(tested["checks"].values(), start=1):
            row.update(result="pass", record=f"UT-{index}", reviewedOn=date.today().isoformat())
        gate.evidence(tested, candidate)
        for name in ("revision", "build", "version", "appSHA256", "metadataSHA256",
                     "reviewNotesSHA256", "pagesSHA256", "checks"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                gate.evidence(tested | {name: None}, candidate)
        for key, value in [("result", "skipped"), ("description", "Different"), ("record", "TBD-4"),
                           ("record", None), ("record", "user@address"), ("reviewedOn", None),
                           ("reviewedOn", (date.today() + timedelta(days=1)).isoformat())]:
            altered = deepcopy(tested)
            altered["checks"]["paper"][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                gate.evidence(altered, candidate)

    def test_a_blank_sheet_never_writes_approval(self):
        candidate = gate.packet({"version": "1.0", "build": "1"}, "a" * 40, "b" * 64, {"text": "x"})
        with patch.object(gate, "reviewed_inputs", return_value=candidate):
            with redirect_stdout(StringIO()) as stdout:
                self.assertEqual(gate.main(["--sheet"]), 0)
            sheet = json.loads(stdout.getvalue())
            self.assertEqual(sheet, candidate)
            with TemporaryDirectory() as tmp, redirect_stderr(StringIO()) as stderr:
                path = Path(tmp) / "draft.json"
                path.write_text(json.dumps(sheet))
                self.assertEqual(gate.main(["--distribution", "--evidence", str(path)]), 1)
                self.assertIn("HOLD", stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
