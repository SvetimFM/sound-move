import HomerContracts
import HomerDomain
import SwiftUI

struct RouteDraft: Equatable {
    var city: String
    var state: String
    var address: Address?
    var full: Bool

    init(_ value: Address? = nil) {
        city = value?.city ?? ""
        state = value?.region ?? ""
        full = value.map {
            !$0.line1.isEmpty || $0.line2 != nil || !$0.postalCode.isEmpty ||
                !["US", "ZZ"].contains($0.country) || $0.latitude != nil || $0.longitude != nil
        } ?? false
        address = full ? value : nil
    }

    var forRequest: RequestStop {
        full ? RequestStop(reviewed: address) : RequestStop(city: city, state: state)
    }

    init(_ start: RequestStop) {
        city = start.city
        state = start.state
        full = false
        address = nil
    }

    func value() throws -> Address {
        if !full { return try MoveAddress.locality(city: city, state: state) }
        guard let address else { throw MoveInputError.required }
        try MoveAddress.validate(address)
        return address
    }
}

struct RouteFields: View {
    let label: String
    @Binding var draft: RouteDraft
    var cityOnly = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if draft.full {
                AddressSearchField(label: label, address: $draft.address, city: draft.city, state: draft.state)
            } else {
                Text(label).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                layout {
                    TextField("City", text: $draft.city)
                        .autocorrectionDisabled().textInputAutocapitalization(.words)
                        .accessibilityLabel("\(label), city")
                    TextField("US state", text: $draft.state)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .frame(maxWidth: size.isAccessibilitySize ? .infinity : 110)
                        .accessibilityLabel("\(label), US state")
                }.textFieldStyle(.roundedBorder).writingToolsBehavior(.disabled).privacySensitive()
            }
            if !cityOnly {
                Button(draft.full ? "Use only a city and state" : "Use a full address") {
                    if draft.full, let address = draft.address {
                        draft.city = address.city
                        draft.state = address.country == "US" ? address.region : ""
                        draft.address = nil
                    }
                    draft.full.toggle()
                }.font(.footnote).frame(minHeight: 44).buttonStyle(.borderless)
            }
        }
    }
}

struct RouteSheet: View {
    let work: MoveWorkspace
    let original: Address
    let destination: Address
    @State private var from: RouteDraft
    @State private var to: RouteDraft

    init(work: MoveWorkspace, from: Address, to: Address) {
        self.work = work
        original = from
        destination = to
        _from = State(initialValue: RouteDraft(from))
        _to = State(initialValue: RouteDraft(to))
    }

    var body: some View {
        MoveEditor(title: "Edit your route", save: {
            try work.refresh()
            let edits = try work.board.changeRoute(from: from.value(), to: to.value(), wasOrigin: original,
                                                  wasDestination: destination, context: work.app.context())
            if !edits.isEmpty { try work.app.commit(edits) }
        }) {
            Section { RouteFields(label: "Moving from", draft: $from) }
            Section { RouteFields(label: "Moving to", draft: $to) }
            Section {
                Text("Updating a home keeps its rooms, belongings and earlier entries. Recheck the mover, prices, reservations and tasks. Enter new building details for each changed address.")
                Text("Street addresses are optional. Keep access codes out of all fields.")
            }
        }
    }
}
