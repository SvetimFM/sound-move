import HomerDomain
import SwiftUI

/// The caller supplies its own heading and accessibility focus.
/// No tap on a permit can choose it, fill fields or confirm the company.
struct PermitRowsView: View {
    let review: QuickMoverCheck.PermitReview
    let paper: String
    let words: MoverWords

    var body: some View {
        let comparison = review.compare(with: paper)
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: words[.severalIntro])
            if review.accountInactive { caution(.inactiveAccount) }
            caution(comparison.note)
            Text(verbatim: words[.severalHeading])
                .font(.subheadline.weight(.medium))
                .accessibilityAddTraits(.isHeader)
            ForEach(review.rows.indices, id: \.self) { index in
                let row = review.rows[index]
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: row.permit).font(.body.weight(.semibold).monospacedDigit())
                        .accessibilityLabel(Text(verbatim: row.permit.map(String.init).joined(separator: " ")))
                    Text(verbatim: words[row.status] + " · " + words[row.temporary ? .temporary : .permanent])
                    if comparison.indices.contains(index) {
                        Text(verbatim: words[.writtenMark]).font(.subheadline.weight(.semibold))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("permit.row.\(index)")
                Divider()
            }
            if review.hasTemporary { Text(verbatim: words[.needTerm]) }
            Text(verbatim: words[.severalAsk])
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func caution(_ key: MoverWords.Phrase) -> some View {
        Label {
            Text(verbatim: words[key])
        } icon: {
            Image(systemName: "exclamationmark.triangle")
        }
        .foregroundStyle(HomerTheme.warning)
    }
}
