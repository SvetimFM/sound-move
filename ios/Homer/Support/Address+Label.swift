import HomerContracts

extension Address {
    /// A short "City, Region" label for move summaries.
    var shortLabel: String {
        let place = [city, region].filter { !$0.isEmpty }.joined(separator: ", ")
        return place.isEmpty ? "Undecided" : place
    }
}
