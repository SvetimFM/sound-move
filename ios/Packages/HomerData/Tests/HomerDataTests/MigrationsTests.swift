import Foundation
import Testing

@testable import HomerData

/// Fix round 1 (finding 1, docs/briefs/phase-2b-make-everything-fit.md "Fix round 1"): this
/// branch's own migration and PR #24's (merged into `main` first) independently claimed to be
/// "the 12th migration" after `v11_captureDimensionsNullable` - both branched off the same point,
/// so merging `main` into this one produced a genuine git conflict in `Migrations.swift`, not
/// just a stylistic mismatch. Resolved by renaming this branch's migration to
/// `v15_homeSizeAndItemDisposition` and registering it after `v14_wipedHouseholds` (PR #24's own
/// last migration) rather than in its original position right after `v11`. These tests pin that
/// fix - encoding `Migrations.swift`'s own header comment ("One migration per phase... a later
/// phase adds a new migration, and never edits an earlier one") as something a future merge can't
/// silently violate again.
struct MigrationsTests {
    @Test func migrationVersionsAreUniqueAndStrictlyIncreasing() {
        let identifiers = Migrations.migrator().migrations
        let versions = identifiers.map(Self.version(of:))
        #expect(versions == versions.sorted(), "migrations must register in strictly increasing version order, but got \(identifiers)")
        #expect(Set(versions).count == versions.count, "no two migrations may claim the same version number, but got \(identifiers)")
    }

    @Test func theMakeEverythingFitMigrationRegistersAfterEveryMigrationPr24AlreadyShipped() {
        let identifiers = Migrations.migrator().migrations
        guard let ownIndex = identifiers.firstIndex(of: "v15_homeSizeAndItemDisposition") else {
            Issue.record("expected v15_homeSizeAndItemDisposition to be registered")
            return
        }
        for shipped in ["v12_documentBlobs", "v13_pendingEventDeletionSubjectIdAndChooserDismissals", "v14_wipedHouseholds"] {
            guard let shippedIndex = identifiers.firstIndex(of: shipped) else {
                Issue.record("expected \(shipped) to be registered")
                continue
            }
            #expect(shippedIndex < ownIndex, "\(shipped) must register before v15_homeSizeAndItemDisposition")
        }
    }

    private static func version(of identifier: String) -> Int {
        let prefix = identifier.split(separator: "_", maxSplits: 1)[0] // e.g. "v12"
        return Int(prefix.dropFirst())! // drop the leading "v"
    }
}
