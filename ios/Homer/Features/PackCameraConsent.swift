import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// A door to the camera only. No camera object, file write or service
/// call is created until the resident has seen the exact plan preview.
struct PackCameraConsent: View {
    let session: BoxPackingSession
    let practice: Bool
    let start: (Bool) -> Void
    @State private var optIn = false
    @AppStorage("walkthrough.haptics") private var haptics = false
    @Environment(\.dismiss) private var dismiss
    private var continuing: Bool { session.stepIndex > 0 }
    private var include: Bool { continuing ? session.sharingPlan : optIn }
    private var plan: CartonSharing { session.planPreview }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HomerSectionHeading(
                        title: "Box \(session.box.number)",
                        detail:
                            "Hold still over the open box, then change the angle as you pack. Keep people, addresses, keys, codes and papers out of view."
                    )
                    Text("Use the written list for anything private or possibly unsafe. The camera can miss hazards. Never approach a hazard for a photo.")
                        .font(.subheadline).foregroundStyle(HomerTheme.warning)
                    if practice {
                        Label(
                            "Practice uses drawings and scripted replies. The camera stays off and nothing goes online.",
                            systemImage: "rectangle.inset.filled"
                        )
                        .font(.subheadline)
                    } else {
                        Text(OnlineDisclosure.carton.message(practice: AppEnvironment.usesSampleGateway))
                        Text(
                            "Pause to stop new checks. A request already sent can finish. The camera stops at \(BoxPackingSession.limit) checked views."
                        )
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    Toggle("Vibrate for new guidance", isOn: $haptics).frame(minHeight: 44)
                        .accessibilityIdentifier("pack.haptics")
                }
                Section {
                    if continuing {
                        Label(
                            include ? "Using the same shared plan" : "Leaving the plan out",
                            systemImage: include ? "list.bullet" : "iphone")
                        Text(
                            "This continues the earlier checks. To change this choice, return to the list and clear the camera suggestions."
                        )
                        .font(.footnote)
                    } else if plan.canInclude {
                        Toggle("Include planned items", isOn: $optIn)
                            .frame(minHeight: 44).accessibilityIdentifier("pack.includePlan")
                    } else {
                        Text(
                            plan.entries.count > 80
                                ? "This plan has more than 80 shareable lines. Use the camera without a plan."
                                : "The camera will check the box without an item list.")
                    }
                    if include {
                        Text("Check these names first. Counts, fragile marks and weight ranges are included.").font(
                            .subheadline)
                        ForEach(plan.entries, id: \.ref) { line in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: "\(line.quantity) × \(line.label)")
                                Text(
                                    "\(InventoryPrecision.range(line.weight.lowLb, line.weight.highLb)) lb · \(InventoryEstimate.packingNote(.inventory, method: line.weight.method, confidence: line.weight.confidence))"
                                )
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                                if line.fragile { Label("Fragile", systemImage: "wineglass").font(.footnote) }
                            }.accessibilityElement(children: .combine)
                        }
                    } else {
                        Text("You can still compare every suggestion with your list and choose links by hand.").font(
                            .footnote)
                    }
                    if plan.hiddenCount > 0 {
                        Text(
                            "\(plan.hiddenCount) lines left out of the preview. Private or unsupported entries stay off this request."
                        ).font(.footnote).foregroundStyle(HomerTheme.warning)
                    }
                } header: {
                    Text("Plan for this scan")
                }
                Section {
                    Text(
                        "You decide what to keep. Saving selected suggestions includes their service usage. A saved picture includes the whole view and may sync with your household."
                    )
                    .font(.subheadline)
                    Button(practice ? "Start practice" : "Share images and start") {
                        start(include)
                        dismiss()
                    }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("pack.start")
                    Button("Return to the list") { dismiss() }.frame(minHeight: 44)
                }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle(practice ? "Practice packing" : "Before packing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
