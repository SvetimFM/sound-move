import HomerDomain
import SwiftUI

/// Federal data day, separate from any resident's check time.
/// The parent reports impossible dates beside other blocking disagreements.
struct ListingDateNote: View {
    let stamp: ListingDataDate
    let words: MoverWords

    var body: some View {
        if stamp.kind != .impossible {
            let reminder = stamp.reminder()
            VStack(alignment: .leading, spacing: 5) {
                if let date = stamp.label(spanish: words.spanish) {
                    Text(verbatim: words[.dataDay] + " · " + date)
                        .font(.subheadline.weight(.semibold))
                }
                if reminder == .dataFuture {
                    Text(verbatim: words[reminder]).foregroundStyle(HomerTheme.warning)
                } else {
                    Text(verbatim: words[reminder]).font(.subheadline)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("directory.dataDay")
        }
    }
}
