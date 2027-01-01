import HomerContracts
import HomerDomain
import SwiftUI

/// The user edits their own address throughout. The optional map is a
/// temporary visual check. Never copy a place result into a saved field.
struct AddressSearchField: View {
    let label: String
    @Binding var address: Address?

    @State private var viewModel = AddressSearchViewModel()
    @State private var searching = false
    @Environment(\.scenePhase) private var phase
    @State private var entry: PostalEntry
    @State private var error: String?
    @Environment(\.dynamicTypeSize) private var size

    init(label: String, address: Binding<Address?>, city: String, state: String) {
        self.label = label
        _address = address
        var initial = PostalEntry(address.wrappedValue)
        if address.wrappedValue == nil {
            let local = try? MoveAddress.locality(city: city, state: state)
            initial.city = local?.city ?? city
            initial.state = local?.region ?? state
            initial.country = "US"
        }
        _entry = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if let address {
                summary(address)
            } else {
                manualForm
            }
        }
        .buttonStyle(.borderless)
        .onDisappear { viewModel.cancel() }
        .onChange(of: phase) { if phase != .active { viewModel.cancel() } }
    }

    private func summary(_ value: Address) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text([value.line1, value.line2].compactMap { $0 }.joined(separator: ", "))
            Text([value.shortLabel, value.postalCode, value.country].filter { !$0.isEmpty }.joined(separator: "  "))
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            Button("Edit address") {
                entry = PostalEntry(value)
                address = nil
                error = nil
            }
            .frame(minHeight: 44).accessibilityLabel("Edit address, \(label)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
    }

    private var searchForm: some View {
        DisclosureGroup("Check on Apple Maps", isExpanded: $searching) {
            VStack(alignment: .leading, spacing: 8) {
                if let query = entry.mapQuery {
                    Text("Only send this street and city search if you are comfortable sharing it with Apple Maps.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    Text(verbatim: query).font(.subheadline.weight(.medium))
                    if viewModel.busy {
                        ProgressView("Checking address…")
                    } else {
                        Button("Search Apple Maps") { viewModel.find(entry) }
                            .frame(minHeight: 44)
                            .accessibilityLabel("Search Apple Maps, \(label)")
                    }
                    if let status = viewModel.status { Text(status).font(.footnote) }
                    if !viewModel.suggestions.isEmpty {
                        CheckedMap(
                            pins: viewModel.suggestions.enumerated().map { index, result in
                                .init(name: "\(index+1)", match: result)
                            })
                        ForEach(Array(viewModel.suggestions.enumerated()), id: \.element.id) { index, match in
                            Text("\(index+1). \(match.title)").font(.subheadline)
                        }
                        Text(
                            "Compare the pins with your address. Edit the form above if needed. Only your own entries will be kept."
                        )
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    if viewModel.busy || !viewModel.suggestions.isEmpty {
                        Button(viewModel.busy ? "Cancel search" : "Clear map") { viewModel.cancel() }.frame(
                            minHeight: 44)
                    }
                } else {
                    Text(
                        "For this optional check, enter a numbered street, city and country code above. US addresses also need a state. Keep the unit separate. You can always continue without Maps."
                    )
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            }.padding(.top, 6)
        }.onChange(of: searching) { if !searching { viewModel.cancel() } }
    }

    private var manualForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Check the street, city and country code. For a US address add the state. Keep access codes out.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            TextField("Street address", text: $entry.street)
                .textContentType(.streetAddressLine1).accessibilityLabel("\(label), street address")
            TextField("Apartment or unit, optional", text: $entry.unit)
                .textContentType(.streetAddressLine2).accessibilityLabel("\(label), apartment or unit, optional")
            TextField("City", text: $entry.city).textContentType(.addressCity).accessibilityLabel("\(label), city")
            let layout =
                size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                TextField("State or region", text: $entry.state)
                    .textContentType(.addressState).accessibilityLabel("\(label), state or region")
                TextField("ZIP, optional", text: $entry.postal)
                    .textContentType(.postalCode).accessibilityLabel("\(label), postal code, optional")
            }
            HStack {
                Text("Country code").font(.subheadline)
                TextField("US", text: $entry.country).textInputAutocapitalization(.characters)
                    .autocorrectionDisabled().accessibilityLabel("\(label), two-letter country code")
                    .frame(maxWidth: 100)
            }
            searchForm
            if let error { Text(error).font(.footnote).foregroundStyle(HomerTheme.danger) }
            Button("Use this address") {
                do {
                    let reviewed = try entry.reviewed()
                    viewModel.cancel()
                    searching = false
                    address = reviewed
                } catch { self.error = error.localizedDescription }
            }
            .frame(minHeight: 44).accessibilityLabel("Use this address, \(label)")
        }
        .textFieldStyle(.roundedBorder)
        .onChange(of: entry) {
            error = nil
            viewModel.cancel()
        }
    }
}
