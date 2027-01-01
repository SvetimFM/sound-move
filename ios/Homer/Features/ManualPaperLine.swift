import HomerData
import HomerDomain
import SwiftUI

/// Read a strip of a temporary picture. This editor doesn't ask Vision
/// to interpret the page or initiate an import, save or online request.
struct ManualPaperLine: View {
    let ticket: PrintedListSession.Draft
    let session: PrintedListSession
    @Environment(\.scenePhase) private var phase
    @FocusState private var keyboard: Field?
    @State private var name: String
    @State private var quantity: String
    @State private var window: PrintedList.Window

    private enum Field: Hashable { case item, count }

    init(ticket: PrintedListSession.Draft, session: PrintedListSession) {
        self.ticket = ticket
        self.session = session
        _name = State(initialValue: ticket.previous?.choice.label ?? "")
        _quantity = State(initialValue: ticket.previous.map { String($0.choice.count) } ?? "")
        _window = State(initialValue: ticket.window)
    }

    private var open: Bool {
        phase == .active && session.draft == ticket && session.page?.id == ticket.source
    }

    var body: some View {
        MoveEditor(title: ticket.previous == nil ? "Type a line" : "Edit typed line", button: "Keep",
                   enabled: open && !name.isEmpty && !quantity.isEmpty) {
            guard open else { throw PrintedListIssue.changed }
            try session.write(ticket, name: name, count: quantity, window: window)
        } content: {
            if let page = session.page, page.id == ticket.source {
                Section {
                    PaperLineViewer(page: page, window: $window)
                } header: {
                    Text("Find the line on your page")
                }
                Section {
                    TextField("Item name", text: $name, axis: .vertical)
                        .focused($keyboard, equals: .item)
                        .autocorrectionDisabled().writingToolsBehavior(.disabled)
                        .privacySensitive().accessibilityIdentifier("paper.typed.name")
                    TextField("Count", text: $quantity)
                        .keyboard(.numberPad).focused($keyboard, equals: .count)
                        .writingToolsBehavior(.disabled).privacySensitive()
                        .accessibilityIdentifier("paper.typed.count")
                        .toolbar {
                            ToolbarItemGroup(placement: .keyboard) {
                                Spacer()
                                if keyboard == .item {
                                    Button("Next") { keyboard = .count }
                                }
                                Button("Done") { keyboard = nil }
                            }
                        }
                } footer: {
                    if session.isOffer {
                        Text("Enter 1 to 500 for an item included in this offer. Skip any unclear quantity, line number, price or exclusion.")
                    } else {
                        Text("Type one item and a count from 1 to 500. Leave out people, codes and prices. Keep adds this line to your checked list.")
                    }
                }
                Section {
                    DisclosureGroup("See the whole page") {
                        Image(decorative: page.image, scale: 1).resizable().scaledToFit()
                            .privacySensitive().accessibilityHidden(true)
                    }
                }
            }
        }
        .opacity(open ? 1 : 0).accessibilityHidden(!open)
    }
}

/// The view only moves over the temporary image. Opening it never
/// changes the count, edits the source or performs another OCR request.
struct PaperLineViewer: View {
    let page: PrintedPage
    @Binding var window: PrintedList.Window
    @State private var zoom = 1

    var body: some View {
        if let strip = page.strip(window) {
            PaperWindow(image: strip, zoom: zoom)
        } else {
            Text("Check this line against the original page.")
        }
        position
        Picker("Magnification", selection: $zoom) {
            Text("Fit").tag(1)
            Text("2×").tag(2)
            Text("3×").tag(3)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("paper.zoom")
        if zoom > 1 {
            Text("Slide the picture sideways to check both ends.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private var position: some View {
        VStack(alignment: .leading, spacing: 4) {
            Slider(value: Binding(get: { Double(window.progress) }, set: { value in
                guard value.isFinite, (0...100).contains(value) else { return }
                window = .init(Int(value.rounded()))
            }), in: 0...100) {
                Text("Position on the page")
            }
            .frame(minHeight: 44)
            .accessibilityValue(location)
            .accessibilityIdentifier("paper.position")
            ViewThatFits(in: .horizontal) {
                HStack {
                    moveButton(up: true)
                    Spacer()
                    Text(location).monospacedDigit()
                    Spacer()
                    moveButton(up: false)
                }.fixedSize(horizontal: true, vertical: false).frame(maxWidth: .infinity)
                VStack(alignment: .leading) {
                    Text(location).monospacedDigit()
                    moveButton(up: true)
                    moveButton(up: false)
                }
            }
        }
    }

    private var location: String {
        switch window.progress {
        case 0: "Top"
        case 100: "Bottom"
        default: "\(window.progress)% down"
        }
    }

    private func moveButton(up: Bool) -> some View {
        Button {
            window = .init(window.progress + (up ? -5 : 5))
        } label: {
            // A Label in this row gets no width for its words on iOS 26, and stacks their letters.
            HStack(spacing: 6) {
                Image(systemName: up ? "chevron.up" : "chevron.down")
                Text(up ? "Up" : "Down")
            }
            .fixedSize().frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.borderless)
        .disabled(up ? window.progress == 0 : window.progress == 100)
        .accessibilityLabel(up ? "Move view up" : "Move view down")
        .accessibilityValue(location)
        .accessibilityIdentifier(up ? "paper.up" : "paper.down")
    }
}

private struct PaperWindow: View {
    let image: CGImage
    let zoom: Int

    var body: some View {
        let ratio = CGFloat(image.width) / CGFloat(image.height)
        GeometryReader { size in
            ScrollView(.horizontal) {
                Image(decorative: image, scale: 1)
                    .resizable().scaledToFit()
                    .frame(width: size.size.width * CGFloat(zoom), height: size.size.height)
                    .accessibilityHidden(true)
            }
            .scrollIndicators(.visible)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .id(zoom)
        }
        .aspectRatio(ratio / CGFloat(zoom), contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: 240, alignment: .leading)
        .privacySensitive()
    }
}
