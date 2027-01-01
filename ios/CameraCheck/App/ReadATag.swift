import HomerData
import HomerDomain
import SwiftUI

struct ReadATag: View {
    @State private var trial = PracticeTags()
    @AccessibilityFocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        CheckPage(title: "Read a label",
                  guide: "Print Test tags or open it on a second screen. Only the practice letters A and B can appear here.") {
            #if targetEnvironment(simulator)
            Text("Use a physical device for this exercise.")
            #else
            if typeSize.isAccessibilitySize {
                method.pickerStyle(.menu)
                    .buttonStyle(.bordered)
            } else {
                method.pickerStyle(.segmented)
            }
            if trial.flow.phase != .reading { instructions }
            reader
            Text("Starting again clears the result. Other codes won’t open a link or add a box.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            #endif
        }
        .onDisappear { trial.clear() }
    }

    private var method: some View {
        Picker("How to read", selection: $trial.method) {
            Text("Tap one").tag(PracticeTags.Method.tap)
            Text("Collect both").tag(PracticeTags.Method.collect)
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier("tags.method")
    }

    @ViewBuilder private var instructions: some View {
        if trial.method == .tap {
            Text("Tap A, resume the camera and tap B. Check each letter against the one you picked.")
        } else {
            Text("Cover B. Show A twice, then uncover B. Keep both borders visible. You don’t need to tap.")
        }
    }

    @ViewBuilder private var reader: some View {
        let token = trial.flow.attempt
        let input = trial.input
        let tap = trial.method == .tap
        if trial.flow.phase == .reading && !tap {
            Text(trial.unrelated && trial.markers.isEmpty
                ? "Different code. Look for A or B."
                : "\(trial.markers.count) of 2 tags  \(trial.labels)")
                .font(.headline)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        } else if trial.hasReading {
            VStack(alignment: .leading, spacing: 8) {
                if !trial.markers.isEmpty {
                    Reading(title: tap ? "Last tap" : "\(trial.markers.count) of 2 tags", value: trial.labels)
                }
                if trial.unrelated {
                    Reading(title: "Different code", value: "Use tag A or B.", warning: true)
                }
                if trial.repeated { Text("A repeated tag counts once.").font(.subheadline) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityFocused($focused)
            .onAppear { focused = true }
            .accessibilityIdentifier("tags.result")
            Button("Clear reading") { trial.clear() }.frame(minHeight: 44)
                .accessibilityHint("Pause the camera and clear the practice letters.")
        }
        LabelReaderPanel(flow: $trial.flow, mode: input,
                         guide: tap ? "Tap the square code you want to test." : "Show both tags to pause the camera.",
                         accessibility: tap ? "Tap one practice code." : "Collect two different practice codes.") { code in
            let previous = trial.labels
            trial.read(code, from: input, attempt: token)
            if trial.flow.phase == .reading && !trial.labels.isEmpty {
                let labels = trial.labels
                if previous != labels { AccessibilityNotification.Announcement(labels).post() }
            }
        }
    }
}
