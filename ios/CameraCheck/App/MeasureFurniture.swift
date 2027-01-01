import HomerContracts
import HomerDomain
import SwiftUI

struct MeasureFurniture: View {
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var activity
    @State private var flow = RoomScanFlow()
    @State private var foreground = false
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        Group {
            if flow.phase == .scanning || flow.phase == .finishing {
                camera(for: flow.attempt).id(flow.attempt)
            } else {
                CheckPage(title: "Measure furniture",
                          guide: "Measure a long table and two chairs with a tape first. Leave walking space. Compare the same objects across three scans.") {
                    switch flow.phase {
                    case .ready:
                        Text("When you start, follow the onscreen directions. Show every edge slowly, then finish the scan.")
                        start
                    case .requesting, .authorized:
                        ProgressView("Checking the camera…")
                        cancel
                    case .failed(let issue):
                        Reading(title: issue.title, value: guidance(issue), warning: true)
                            .accessibilityFocused($focused).onAppear { focused = true }
                        if issue.canRetry { start }
                    case .choosing:
                        if let survey = flow.survey { review(survey) }
                        CheckButton(title: "Clear and scan again", icon: "arrow.clockwise", action: begin)
                        Button("Clear measurements", action: reset).frame(minHeight: 44)
                    case .scanning, .finishing, .saving, .changed, .closed:
                        Button("Return to instructions", action: reset).frame(minHeight: 44)
                    }
                }
            }
        }
        .task(id: flow.phase) {
            let token = flow.attempt
            switch flow.phase {
            case .requesting:
                guard !Task.isCancelled else { return }
                let issue = await RoomPlanDeviceSupport.cameraPermission()
                guard !Task.isCancelled else { return }
                flow.permission(issue, for: token, active: foreground)
            case .finishing:
                do { try await Task.sleep(for: RoomScanFlow.processingLimit) } catch { return }
                guard !Task.isCancelled else { return }
                flow.timeout(for: token)
            default: break
            }
        }
        .onChange(of: activity, initial: true) { _, phase in
            foreground = phase == .active
            switch phase {
            case .active: flow.becameActive()
            case .background: flow.background()
            default: flow.resignActive()
            }
        }
        .onDisappear { flow.close() }
    }

    private var start: some View {
        CheckButton(title: "Start room camera", icon: "viewfinder", action: begin)
    }

    private var cancel: some View {
        Button("Cancel scan", action: reset).frame(minHeight: 44)
    }

    private func begin() {
        guard activity == .active else { return }
        focused = false
        flow.begin()
    }

    private func reset() {
        flow.close()
        flow = RoomScanFlow()
        focused = false
    }

    private func guidance(_ issue: RoomScanGate.Problem) -> String {
        switch issue {
        case .unsupported: "Use a device with LiDAR and RoomPlan support."
        case .denied: "Allow camera access for Camera Check in Settings to continue."
        case .restricted: "Camera use is restricted on this device."
        case .unavailable, .interrupted, .timeout, .unknown: "No measurements to review. Try again from a clear spot."
        case .tooLarge, .insufficient, .tooHot, .tracking: issue.guidance
        }
    }

    private func camera(for token: UUID) -> some View {
        VStack(spacing: 0) {
            #if canImport(RoomPlan)
            RoomPlanCaptureRepresentable(finishing: flow.phase == .finishing) { result in
                guard activity == .active else { return }
                flow.receive(result, for: token)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            #else
            Text("Use a device with RoomPlan.")
            #endif
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) { controls.fixedSize(horizontal: true, vertical: false) }
                VStack(spacing: 4) { controls }
            }.padding().background(HomerTheme.surface)
        }
        .navigationTitle("Room scan")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var controls: some View {
        cancel
        if flow.phase == .scanning {
            Button("Finish scan") { flow.finish() }
                .buttonStyle(.borderedProminent).controlSize(.large).frame(minHeight: 44)
        } else {
            ProgressView("Processing scan…")
        }
    }

    @ViewBuilder private func review(_ survey: RoomSurvey) -> some View {
        Text(survey.lines.isEmpty ? "No pieces measured" : "Check \(survey.lines.count) pieces")
            .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focused).onAppear { focused = true }
        Text("Width × depth × height. Look for swapped sides, missing items and repeats. Confidence describes the object type. Check fit and clearance with a tape.")
        ForEach(survey.lines) { line in
            let item = line.object
            let inches = RoomMeasurement.inches.object(item, locale: locale)
            let feet = RoomMeasurement.feet.object(item, locale: locale)
            let name = survey.name(of: line)
            VStack(alignment: .leading, spacing: 6) {
                Text(name).font(.headline)
                Text(inches.value).monospacedDigit()
                Text(feet.value).monospacedDigit()
                Text(RoomMeasurement.confidence(item)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name). \(inches.spoken). \(feet.spoken). \(RoomMeasurement.confidence(item)).")
            Divider()
        }
        Reading(title: "Left out",
                value: "Fixed features · \(survey.fixtures)\nInvalid sizes · \(survey.unusable)\nOver the limit · \(survey.overLimit)\nRoom measurements omitted · \(survey.omittedLayout)")
        ScanLayout(dimensions: survey.dimensions, surfaces: survey.surfaces, unit: .feet)
    }
}
