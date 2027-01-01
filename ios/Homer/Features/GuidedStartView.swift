import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct GuidedStartView: View {
    let basis: WalkthroughRoom
    let practice: Bool
    let busy: Bool
    let problem: String?
    let begin: (WalkthroughRoom.Sharing) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var sharing = WalkthroughRoom.Sharing()
    @AppStorage("walkthrough.haptics") private var haptics = false
    @AccessibilityFocusState private var feedback: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        Text(verbatim: basis.room.name).font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                        if practice {
                            Label(
                                "Practice with a sample room. No camera or online request.",
                                systemImage: "rectangle.inset.filled"
                            )
                            .font(.headline)
                        }
                        HomerSectionHeading(
                            title: "Before you start",
                            detail:
                                "Stand somewhere steady. Point the camera at your things and pause for each view. Keep people, keys, access codes and private papers out of the picture."
                        )
                        if !practice {
                            Text(OnlineDisclosure.walkthrough.message(practice: AppEnvironment.usesSampleGateway))
                        }
                        Text(
                            "You decide which items and whole photos to save. The review stays in memory until you choose. Saved records can sync with your household."
                        )
                        Text(
                            "Pause to stop the camera. A request already sent can finish. Close to discard this walkthrough."
                        )
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        Toggle("Vibrate for new guidance", isOn: $haptics)
                            .frame(minHeight: 44).accessibilityIdentifier("walkthrough.haptics")
                        if basis.measured != nil || !basis.known.isEmpty {
                            Divider()
                            HomerSectionHeading(
                                title: "Include more context?",
                                detail:
                                    "These choices apply only to this walkthrough. Homer still checks for similar items on this device."
                            )
                            if let measured = basis.measured {
                                Toggle("Room measurement", isOn: $sharing.measurement)
                                    .frame(minHeight: 44).accessibilityIdentifier("walkthrough.measurement")
                                Text(
                                    verbatim:
                                        "Object types, sizes and any room layout saved on \(measured.takenAt.formatted())."
                                )
                                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                                if basis.measurementHasRemovedItems {
                                    Text("This scan may still include an item you removed. Check the measurements before sharing.")
                                        .foregroundStyle(HomerTheme.warning)
                                }
                                RoomSurveyLink(capture: measured, room: basis.room, moveID: basis.moveID)
                            }
                            if !basis.visibleItems(.init(itemNames: true, measurement: sharing.measurement)).isEmpty {
                                Toggle("Earlier item names and counts", isOn: $sharing.itemNames)
                                    .frame(minHeight: 44).accessibilityIdentifier("walkthrough.items")
                                if sharing.itemNames {
                                    Text(
                                        "These names, categories and counts can help avoid repeats. Turn this off to keep them on this device."
                                    )
                                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                                    ForEach(basis.visibleItems(sharing), id: \.ref) { item in
                                        VStack(alignment: .leading) {
                                            Text(verbatim: "\(item.quantity) × \(item.label)")
                                            Text(
                                                verbatim:
                                                    "\(item.category.displayName) · \(item.status == .confirmed ? "Saved" : "Measured")"
                                            )
                                            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                                        }.accessibilityElement(children: .combine)
                                    }
                                }
                            }
                        }
                        if let problem {
                            Text(verbatim: problem).foregroundStyle(HomerTheme.warning)
                                .id("opening-error").accessibilityFocused($feedback)
                        }
                        if busy {
                            ProgressView("Checking this room…")
                        } else {
                            Button(practice ? "Start practice" : "Share images and start") { begin(sharing) }
                                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("walkthrough.start")
                            Button("Back to room") { dismiss() }.frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }.homerContent().disabled(busy)
                }
                .homerScreen()
                .onChange(of: problem) { _, error in
                    if error != nil {
                        proxy.scrollTo("opening-error", anchor: .center)
                        feedback = true
                    }
                }
            }
            .navigationTitle("Walkthrough")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .onChange(of: sharing.measurement) { _, active in
            if !active && basis.visibleItems(.init(itemNames: true)).isEmpty { sharing.itemNames = false }
        }
    }
}
