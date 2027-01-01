"""iCloud refuses a production save of a record type that nobody deployed. The schema file is what
gets deployed, so it has to name every type and field the app saves."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parent.parent
SCHEMA = (ROOT / "ios/Config/cloudkit.ckdb").read_text()
APP = (ROOT / "ios/Packages/HomerData/Sources/HomerData/CloudKit/CloudKitSyncTransport.swift").read_text()


class CloudKitSchemaTests(unittest.TestCase):
    def test_every_type_and_field_the_app_saves_is_in_the_schema(self):
        names = dict(re.findall(r'static let (\w+RecordType) = "(\w+)"', APP))
        types = {name: body for name, body in re.findall(r"RECORD TYPE (\w+) \((.*?)\n    \);", SCHEMA, re.S)}
        self.assertEqual(set(names.values()) | {"Users"}, set(types))
        saved = set()
        for block in re.split(r"let record = CKRecord\(recordType: Self\.", APP)[1:]:
            kind = names[re.match(r"\w+", block)[0]]
            for private, field in re.findall(r'record(\.encryptedValues)?\["(\w+)"\] =', block.split("return record")[0]):
                saved.add((kind, field))
                self.assertRegex(types[kind], rf"\b{field}\s+{'ENCRYPTED BYTES' if private else 'ASSET'},")
        self.assertEqual({kind for kind, _ in saved}, set(names.values()))

    def test_a_household_can_be_counted_before_it_is_opened(self):
        # CKQuery with a TRUEPREDICATE needs this index.
        event = SCHEMA.split("RECORD TYPE Event")[1].split(");")[0]
        self.assertRegex(event, r'"___recordID"\s+REFERENCE QUERYABLE')


if __name__ == "__main__":
    unittest.main()
