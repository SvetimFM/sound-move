import HomerDomain
import SwiftUI

struct QuotePriceListCheck: View {
    @Environment(\.dismiss) private var dismiss
    let entries: QuoteFigures
    let save: (QuoteEdit) throws -> Void
    @State private var checked = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Text("Check the complete list").font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            if let note = entries.breakdownNote {
                Label(note, systemImage: "text.magnifyingglass").foregroundStyle(HomerTheme.warning)
            }
            Text(
                "Check the description and sign on every line against your copy. Count each service once. Go back to add a missing line or change one."
            )
            if !entries.earlierDecisions.isEmpty {
                Text("Earlier household entries").font(.headline).accessibilityAddTraits(.isHeader)
                Text("These are separate from the lines below. Check which ones belong on this version.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                ForEach(entries.earlierDecisions, id: \.self) { entry in
                    Text(verbatim: entry).monospacedDigit()
                }
            }
            Text("Current lines").font(.headline).accessibilityAddTraits(.isHeader)
            if entries.charges.isEmpty {
                Text("This reading has no listed charges or credits.")
            } else {
                ForEach(entries.charges) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.title).font(.caption.weight(.medium)).foregroundStyle(HomerTheme.secondaryInk)
                        if let value = row.presentedValue {
                            Text(verbatim: value).monospacedDigit()
                        } else {
                            Text(row.caption).font(.body.weight(.medium))
                            if let initial = row.original {
                                Text(verbatim: initial).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if entries.canCheckList {
                Divider()
                Toggle("I checked all charges, credits and omissions against the original.", isOn: $checked)
                    .accessibilityIdentifier("quote.list.checked")
                Text(
                    "This records the list for calculation. It doesn’t accept the mover’s price or change a signed agreement."
                )
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(
                        HomerTheme.danger)
                }
                Button("Use the checked list") {
                    do {
                        try save(.checkPriceLines)
                        dismiss()
                    } catch let issue as MoveInputError {
                        error = issue.localizedDescription
                    } catch {
                        self.error = "Couldn’t record this check. Reopen the document and try again."
                    }
                }
                .buttonStyle(HomerPrimaryButtonStyle())
                .disabled(!checked)
                .accessibilityIdentifier("quote.list.confirm")
            }
        }
        .homerContent()
    }
}
