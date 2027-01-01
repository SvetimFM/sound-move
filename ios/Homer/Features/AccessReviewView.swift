import HomerContracts
import HomerDomain
import SwiftUI

struct AccessReviewButton: View {
    let work: MoveWorkspace
    @State private var presenting = false

    var body: some View {
        Button { presenting = true } label: {
            Label(work.board.requirements == nil ? "Add building access and services" : "Edit access and services",
                  systemImage: "building.2")
                .frame(minHeight: 44)
        }
        .openSheet(isPresented: $presenting) { AccessReviewView(work: work) }
    }
}

private struct AccessReviewView: View {
    let work: MoveWorkspace
    @State private var draft: RequirementsDraft

    init(work: MoveWorkspace) {
        self.work = work
        _draft = State(initialValue: .init(work.board))
    }

    var body: some View {
        MoveEditor(title: "Access and services", save: {
            try work.save(.requirements(draft))
        }) {
            Text("Enter what you know once for all the offers you compare. Homer asks about possible fees. The written estimate determines what’s included.")
            AccessSection(title: "At pickup", fields: $draft.pickup)
            AccessSection(title: "At delivery", fields: $draft.delivery)
            let suggestions = draft.accessTopics
            Section {
                ForEach(MovingService.allKnown, id: \.self) { service in
                    if suggestions.contains(service) {
                        Label(service.label + " · From access details", systemImage: "building.2")
                            .font(.subheadline)
                    } else {
                        Toggle(service.label, isOn: Binding(get: { draft.selected.contains(service) }, set: { included in
                            if included { draft.selected.insert(service) } else { draft.selected.remove(service) }
                        }))
                    }
                }
            } header: { Text("What else should each estimate cover?") } footer: {
                Text("Removing a topic takes its fees out of your current comparison. Prior records stay in Activity.")
            }
        }
    }
}

private struct AccessSection: View {
    let title: String
    @Binding var fields: AccessFields

    var body: some View {
        Section {
            TextField("Flights to carry on foot", text: $fields.stairs).keyboard(.numberPad)
                .accessibilityLabel("\(title), stair flights")
            Picker("Need an elevator?", selection: $fields.elevator) {
                Text("Unknown").tag(Bool?.none)
                Text("Yes").tag(Optional(true))
                Text("No").tag(Optional(false))
            }
            TextField("Rough feet from curb to door", text: $fields.carry).keyboard(.numberPad)
                .accessibilityLabel("\(title), distance from curb in feet")
            Picker("Truck access", selection: $fields.truck) {
                ForEach(BuildingAccessTruck.allKnown, id: \.self) { Text($0.label).tag($0) }
            }
        } header: { Text(title) } footer: {
            Text("Leave unknown counts blank. Use 0 when there are none.")
        }
    }
}
