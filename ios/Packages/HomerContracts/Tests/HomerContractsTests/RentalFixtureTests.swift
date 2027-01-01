import Testing

@testable import HomerContracts

@Suite struct RentalFixtureTests {
    @Test func rentalFormsKeepExplicitNullsAndReportShapes() throws {
        try FixtureRoundTrip.verify(RentalConcern.self, directory: "RentalConcern")
        try FixtureRoundTrip.verify(RentalArea.self, directory: "RentalArea")
        try FixtureRoundTrip.verify(RentalWalk.self, directory: "RentalWalk")
        try FixtureRoundTrip.verify(MoveRentalRecorded.self, directory: "MoveRentalRecorded")
        try FixtureRoundTrip.verify(SeattleRental.self, directory: "SeattleRental")
        try FixtureRoundTrip.verify(SeattleRentalFile.self, directory: "SeattleRentalFile")
    }
}
