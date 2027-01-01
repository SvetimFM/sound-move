import HomerContracts
import HomerDomain
import SwiftUI

struct SeparateArrivalSheet: View {
    let work: MoveWorkspace
    @State private var review: SeparateReview

    init(work: MoveWorkspace, review: SeparateReview) {
        self.work = work
        _review = State(initialValue: review)
    }

    var body: some View {
        MoveEditor(
            title: "Off the load", enabled: review.reason == nil,
            save: {
                guard try work.saveSeparate(review) else {
                    work.problem = MoveWorkspace.observationRefreshMessage
                    return
                }
            }
        ) {
            subject
            if review.line.separateConflict { conflict }
            if !review.options.isEmpty {
                choices
                if review.choice != nil { confirmation }
            }
            history
        }
    }

    private var subject: some View {
        let line = review.line
        return Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: line.label).font(.headline)
                Text(verbatim: line.room)
                if line.approximate { Text("Estimated quantity · \(line.quantity)").font(.subheadline) }
                if let summary = line.contents { Text(verbatim: summary) }
                if !review.linkedBoxes.isEmpty {
                    Text("Listed in \(review.linkedBoxes.map { "Box \($0)" }.joined(separator: ", "))").font(
                        .subheadline)
                }
                if line.fragile { Label("Fragile", systemImage: "wineglass") }
                if line.highValue { Label("High value", systemImage: "lock") }
                if let sticker = review.sticker {
                    if sticker.needsReview {
                        Label(sticker.summary, systemImage: "exclamationmark.triangle").foregroundStyle(
                            HomerTheme.warning)
                        ForEach(sticker.versions, id: \.id) { version in
                            InspectionStickers(codes: version.codes)
                        }
                    } else {
                        InspectionStickers(codes: sticker.codes)
                    }
                }
            }
            if !line.separateConflict { Text(line.separateStatus).font(.headline) }
            if let room = review.placedIn { LabeledContent("Now in", value: room) }
            if let clash = line.collision {
                Label(clash.warning, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                BoxFinderLink(
                    move: review.moveID, home: review.originID, box: line.id,
                    label: "Compare contents or photos")
                Toggle("I matched the carton to this record", isOn: $review.matchedCarton)
                    .accessibilityIdentifier("separate.match")
            }
        } footer: {
            if line.subject == .box {
                Text("This checks the carton only. Check each item inside separately.")
            } else if !review.linkedBoxes.isEmpty {
                Text("This affects the item only. Each carton keeps its own status.")
            }
        }
    }

    private var conflict: some View {
        let line = review.line
        return Section {
            Label(line.separateStatus, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
            if line.separate.incomplete {
                Text(SeparateError.earlier.localizedDescription)
            }
            if line.separate.competing || line.separate.changedQuantity {
                ForEach(line.separate.versions) { record in entry(record) }
                if !line.separate.incomplete {
                    Text("Compare these checks before deciding for the whole line. Earlier checks stay in history.")
                }
            }
            if line.otherHandoff {
                if let note = line.deliveryNote {
                    Text(note.value.summary).font(.headline)
                    timestamp(note.occurredAt)
                }
                if let time = line.scanAt {
                    Text("Carton delivery or opening scan")
                    timestamp(time)
                }
                if line.loaded { Text("A loading scan followed the pickup decision.") }
                if line.unloadingAfterPickup { Text("An unloading scan followed the pickup decision.") }
                Text(
                    "The shipment count includes this line. Check the original records before using it in a claim. If you’re unsure, cancel and keep the report for review."
                )
            }
        }
    }

    private func entry(_ record: SeparateRecord) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(record.value.choice.title)
            Text("Quantity · \(record.value.expected)").font(.subheadline)
            timestamp(record.occurredAt)
            if record.value.pickupId != review.line.pickupNote?.id {
                Text("Earlier pickup").font(.footnote)
            }
        }
    }

    private func timestamp(_ date: Date) -> some View {
        Text(date, format: .dateTime.month().day().year().hour().minute())
            .font(.caption).foregroundStyle(HomerTheme.secondaryInk)
    }

    private var choices: some View {
        Section {
            ForEach(review.options, id: \.self) { value in
                let selected = review.choice == value
                Button {
                    review.choice = value
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .accessibilityHidden(true)
                        Text(title(value)).multilineTextAlignment(.leading)
                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("separate.choice." + value.rawValue)
            }
        } header: {
            Text("What have you checked?")
        } footer: {
            if !review.line.otherHandoff && !review.line.personal && !review.options.contains(.here) {
                Text(
                    "Keep this off the shipment by closing the sheet. You can confirm it at home once delivery starts.")
            }
        }
    }

    private func title(_ value: SeparateChoice) -> String {
        switch value {
        case .here: review.line.isGroup ? "I have all \(review.line.quantity) at home" : "I have it at home"
        case .apart: review.line.personal ? "Withdraw the home confirmation" : "Keep separate · location unconfirmed"
        case .shipment: "Return to the shipment list"
        case .unrecognized: "Review the earlier choice"
        }
    }

    private var confirmation: some View {
        Section {
            switch review.choice {
            case .here:
                if review.needsCount {
                    if review.line.quantity == 1 {
                        Text("This quantity was an estimate. Enter 1 only if it matches the item you see.")
                    } else {
                        Text("Count all \(review.line.quantity) pieces. If only some are here, leave the group separate.")
                    }
                    TextField("How many are here?", text: $review.count)
                        .keyboard(.numberPad).accessibilityIdentifier("separate.count")
                    if !review.count.isEmpty && review.count != String(review.line.quantity) {
                        Text(SeparateError.count(review.line.quantity).localizedDescription)
                            .font(.footnote).foregroundStyle(HomerTheme.warning)
                    }
                }
                Text("This adds a household arrival. The shipment count stays the same.")
            case .apart:
                Text("Keep this off the shipment. Its location will be unconfirmed.")
            case .shipment:
                let unit = review.line.subject == .box ? "Cartons" : "Item pieces"
                if review.total == review.newTotal {
                    LabeledContent(unit + " on shipment", value: "\(review.total) · unchanged")
                } else {
                    LabeledContent(unit + " on shipment", value: "From \(review.total) to \(review.newTotal)")
                }
                Text("Keep the actual reports and scans. Record any new loading or delivery check separately.")
            default:
                EmptyView()
            }
            if review.choice != .here && review.line.personal && review.line.subject == .item {
                Text(
                    "This takes it out of Home and pauses any care reminder. Your earlier room records stay in history."
                )
            }
            Toggle("I checked the label and the change", isOn: $review.confirmed)
                .accessibilityIdentifier("separate.confirm")
                .accessibilityHint(review.reason?.errorDescription ?? "Ready to save.")
            if review.confirmed, let reason = review.reason?.errorDescription,
               !review.needsCount || review.count.isEmpty || review.count == String(review.line.quantity) {
                Label(reason, systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(HomerTheme.warning)
            }
        } footer: {
            Text("Saving won’t create a mover receipt, record a scan or send a message.")
        }
    }

    private var history: some View {
        Section {
            DisclosureGroup("Pickup and household history") {
                ConditionHistory(work: work, line: review.line)
                ForEach(review.line.separate.records) { record in entry(record) }
            }
        }
    }
}
