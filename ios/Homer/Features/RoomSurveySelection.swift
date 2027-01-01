import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct RoomSurveySelection: View {
    @Binding var flow: RoomScanFlow
    let survey: RoomSurvey
    let shown: RoomScanFlow.Choices
    let token: UUID
    @State private var unit: RoomMeasurement = .feet
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
            if survey.lines.isEmpty {
                Text("Try a closer pass in good light. You can also return to Rooms to add items by hand or from a list.")
            } else {
                Text("Keep only what’s moving. Each switch keeps one piece.")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { selectionActions }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { selectionActions }
                }
                if flow.cleared?.layout == true {
                    Text("Undo will also restore your room measurements.")
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
                Text("Approximate width × depth × height. Measure the actual item and opening with a tape measure. Weight is estimated separately.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                ScanUnits(unit: $unit)
                group(.furniture, "Furniture", "Check for repeats and anything staying behind.")
                group(.checkOwnership, "Does it belong to you?", "Choose any storage or appliances you’re taking.")
                group(.uncertain, "Check the match", "Choose only pieces you recognize. You can rename them in review.")
            }
            if survey.fixtures + survey.unusable + survey.overLimit > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Left out").font(.headline).accessibilityAddTraits(.isHeader)
                    if survey.fixtures > 0 {
                        Text("Fixed features such as stairs or sinks · \(survey.fixtures)")
                            .accessibilityIdentifier("survey.fixtures")
                    }
                    if survey.unusable > 0 {
                        Text("Incomplete or out-of-range measurements · \(survey.unusable)")
                    }
                    if survey.overLimit > 0 {
                        Text("Beyond the 64-piece limit · \(survey.overLimit). Scan a smaller area to pick these up.")
                    }
                }.font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            if !survey.lines.isEmpty && (survey.hasLayout || survey.omittedLayout > 0) {
                VStack(alignment: .leading, spacing: 10) {
                    if survey.hasLayout {
                        Toggle("Also save room measurements", isOn: Binding(
                            get: { survey.includeLayout }, set: { flow.keepLayout($0, for: token) }
                        ))
                        .font(.headline).frame(minHeight: 44)
                        .accessibilityIdentifier("survey.layout")
                        ScanLayout(dimensions: survey.dimensions, surfaces: survey.surfaces, unit: unit)
                    }
                    if survey.omittedLayout > 0 {
                        Text("Room measurements left out because of missing sizes or the 64-surface limit · \(survey.omittedLayout)")
                            .font(.footnote).foregroundStyle(HomerTheme.warning)
                    }
                }.homerSurface()
            }
        }
    }

    @ViewBuilder private var selectionActions: some View {
        Text("\(survey.selected.count) of \(survey.lines.count) selected")
            .font(.headline).monospacedDigit().accessibilityIdentifier("survey.count")
        if let previous = flow.cleared {
            Button {
                flow.undoClear(previous)
            } label: {
                Label("Undo clear", systemImage: "arrow.uturn.backward")
                    .frame(minHeight: 44)
            }
            .accessibilityHint(previous.layout ? "Restores your pieces and room measurements." : "Restores your previous pieces.")
            .accessibilityIdentifier("survey.undo")
        } else if !shown.isEmpty {
            Button(shown.layout ? "Clear pieces and layout" : "Clear choices") {
                flow.clear(shown)
            }
            .frame(minHeight: 44)
            .accessibilityHint("Start with nothing selected. You can undo this until you change a switch.")
            .accessibilityIdentifier("survey.clear")
        }
    }

    @ViewBuilder private func group(_ reason: RoomSurvey.Line.Reason, _ title: String, _ note: String) -> some View {
        let lines = survey.lines.filter { $0.reason == reason }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                HomerSectionHeading(title: title, detail: note)
                ForEach(lines) { line in
                    Divider()
                    let name = survey.name(of: line)
                    let item = line.object
                    let reading = unit.object(item, locale: locale)
                    Toggle(isOn: Binding(
                        get: { survey.selected.contains(line.id) },
                        set: { flow.select(line.id, included: $0, for: token) }
                    )) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(name).font(.headline)
                            Text(reading.value).monospacedDigit()
                            Text(RoomMeasurement.confidence(item)).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel("\(name). \(reading.spoken). \(RoomMeasurement.confidence(item))")
                    .accessibilityIdentifier("survey.item.\(line.id)")
                }
            }.homerSurface()
        }
    }

}

/// Historical measurements can be read without a LiDAR device, the
/// gateway or the original review. The parent supplies only room surveys.
struct SavedRoomSurvey: View {
    let capture: CaptureProjection
    let room: RoomProjection
    let moveID: UUID

    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var activity
    @State private var unit: RoomMeasurement = .feet
    @Environment(\.locale) private var locale
    @State private var summary: RoomPlanSummary?
    @State private var failed = false
    @State private var retry = UUID()

    var body: some View {
        NavigationStack {
            ScrollView {
                if activity == .active && app.household?.id == room.householdId {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        HomerSectionHeading(title: room.name, detail: capture.takenAt.formatted())
                        if let summary {
                            details(summary)
                        } else if failed {
                            Text("Couldn’t open this scan. Return to the room and use Check file to look for a saved copy.")
                            Button("Try again") { retry = UUID() }.buttonStyle(.bordered)
                        } else {
                            ProgressView("Opening scan…")
                        }
                    }
                    .homerContent()
                }
            }
            .homerScreen()
            .navigationTitle("Saved measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onChange(of: activity) { _, phase in
            if phase == .background { summary = nil; dismiss() }
        }
        .onChange(of: app.household?.id) { _, id in
            if id != room.householdId { summary = nil; dismiss() }
        }
        .task(id: retry) {
            failed = false
            do {
                let value = try await app.store.readRoomSurvey(capture, room: room, moveID: moveID, files: app.captureBlobStore)
                guard !Task.isCancelled, app.household?.id == room.householdId else { return }
                summary = value
            } catch { if !Task.isCancelled { failed = true } }
        }
    }

    @ViewBuilder private func details(_ value: RoomPlanSummary) -> some View {
        HomerSectionHeading(
            title: "Scanned objects (\(value.objects.count))",
            detail: "Original scan, approximate width × depth × height. Measure the item and opening by hand. Check Rooms for confirmed items.")
        ScanUnits(unit: $unit)
        ForEach(value.objects.indices, id: \.self) { index in
            let item = value.objects[index]
            let reading = unit.object(item, locale: locale)
            let name = InventoryCandidateFactory.measuredLabel(for: item.category)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.headline)
                Text(reading.value).monospacedDigit()
                Text(RoomMeasurement.confidence(item)).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name), \(index + 1) of \(value.objects.count). \(reading.spoken). \(RoomMeasurement.confidence(item))")
            Divider()
        }
        if value.dimensions != nil || !value.surfaces.isEmpty {
            HomerSectionHeading(title: "Room measurements")
            ScanLayout(dimensions: value.dimensions, surfaces: value.surfaces, unit: unit)
        } else {
            Text("No room layout saved.").foregroundStyle(HomerTheme.secondaryInk)
                .accessibilityIdentifier("survey.no-layout")
        }
    }
}

/// Opening the local record never toggles a sharing choice.
struct RoomSurveyLink: View {
    let capture: CaptureProjection
    let room: RoomProjection
    let moveID: UUID
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label("Check saved measurements", systemImage: "ruler")
                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("survey.check")
        .openSheet(isPresented: $showing) {
            SavedRoomSurvey(capture: capture, room: room, moveID: moveID)
        }
    }
}
