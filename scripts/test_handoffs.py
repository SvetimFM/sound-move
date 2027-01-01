"""Reject a handoff that ran the wrong or incomplete set of Swift examples."""

from hashlib import sha256
from pathlib import Path
import runpy
import unittest


helper = runpy.run_path(str(Path(__file__).with_name("check-handoffs.py")))
check = helper["check_inputs"]


def line(name, data):
    return b"Homer practice input " + name + b" " + sha256(data).hexdigest().encode() + b"\n"


class RehearsalInputs(unittest.TestCase):
    def test_exact_new_files_in_either_order(self):
        a, b = line(b"guide", b"inventory"), line(b"delivery", b"revised")
        for result in (a + b, b + b"Other test output\n" + a):
            check(result, b"inventory", b"revised")

    def test_guide_must_use_the_exact_room_list(self):
        expected = sha256(b"fresh").hexdigest().encode()
        helper["check_list_receipt"](b"fresh", expected)
        for data, receipt in [(b"fixture", expected), (b"fresh", b""), (b"fresh", expected * 2),
                              (b"fresh", expected + b"\n"), (b"", sha256(b"").hexdigest().encode())]:
            with self.subTest(data=data, receipt=receipt), self.assertRaises(ValueError):
                helper["check_list_receipt"](data, receipt)

    def test_room_estimate_requires_its_own_acknowledgement(self):
        record = line(b"survey", b"new room estimate")
        files = [(b"survey", b"new room estimate")]
        helper["check_receipts"](record, files)
        for actual in (b"", record + record, line(b"guide", b"new room estimate"),
                       line(b"survey", b"old room estimate"), line(b"survey", b"room list")):
            with self.subTest(actual=actual), self.assertRaises(ValueError):
                helper["check_receipts"](actual, files)

    def test_wrong_sources_and_old_or_missing_tests(self):
        a, b = line(b"guide", b"inventory"), line(b"delivery", b"revised")
        for result in (b"All tests passed\n", a, b, a + b + b,
                       a + line(b"delivery", b"fixture"), b + line(b"guide", b"fixture"),
                       line(b"delivery", b"inventory") + line(b"guide", b"revised")):
            with self.subTest(result=result), self.assertRaises(ValueError):
                check(result, b"inventory", b"revised")


if __name__ == "__main__":
    unittest.main()
