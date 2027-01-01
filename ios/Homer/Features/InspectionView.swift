import HomerData
import HomerDomain
import SwiftUI

/// Only offer comparisons between eligible photos of this line. With a
/// new selection, the button names that draft explicitly.
struct InspectionButtons: View {
    let work: MoveWorkspace
    let review: ConditionReview
    let draft: ConditionDraftPhoto?
    @State private var chosen: ConditionPair?

    var body: some View {
        let choices = ConditionPair.available(for: review, on: work.board, draft: draft?.source)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(choices) { pair in
                Button {
                    chosen = pair
                } label: {
                    Label(pair.buttonTitle, systemImage: "rectangle.split.2x1")
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("compare.\(pair.earlier.rawValue)")
            }
        }
        .openSheet(item: $chosen) { pair in
            InspectionView(work: work, pair: pair, draft: draft)
        }
    }
}

private struct InspectionView: View {
    let work: MoveWorkspace
    let pair: ConditionPair
    let draft: ConditionDraftPhoto?
    @State private var session = InspectionSession()
    @State private var refresh = UUID()
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if phase == .active, let views = session.views {
                            HomerSectionHeading(title: pair.review.line.label)
                            mode.id("photographs")
                            photographs(views)
                            controls
                            Divider()
                            suggestions(proxy)
                            Text(
                                "The times shown are when photos were saved in Sound Move. Check dates on the originals. This view stays on this device and doesn’t change the report."
                            )
                            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        } else if let failure = session.failure {
                            Label(failure.localizedDescription, systemImage: "photo.badge.exclamationmark")
                            if failure != .stale {
                                Button("Check again") { refresh = UUID() }.buttonStyle(.bordered)
                                if case .saved(let earlier) = pair.first {
                                    OriginalAction(app: work.app, target: .picture(earlier.id, move: pair.review.moveID),
                                                   title: "Check earlier photo")
                                }
                                if case .saved(let later) = pair.second {
                                    OriginalAction(app: work.app, target: .picture(later.id, move: pair.review.moveID),
                                                   title: "Check later photo")
                                }
                            }
                        } else {
                            ProgressView("Checking these two photos…")
                        }
                    }.homerContent()
                }
            }
            .homerScreen()
            .navigationTitle("Compare photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        session.clear()
                        dismiss()
                    }
                    .accessibilityIdentifier("compare.close")
                }
            }
        }
        .task(id: phase == .active ? refresh : nil) {
            guard phase == .active else { return }
            await session.watch(pair, draft: draft, store: work.app.store, storage: work.app.captureBlobStore)
        }
        .onChange(of: phase) { if phase != .active { session.clear() } }
        .onChange(of: work.app.fileRevision) { refresh = UUID() }
        .onDisappear { session.clear() }
    }

    private var mode: some View {
        @Bindable var session = session
        let picker = Picker("Photos to show", selection: $session.layout) {
            ForEach(InspectionLayout.allCases) { layout in Text(layout.label).tag(layout) }
        }
        return Group {
            if size.isAccessibilitySize {
                LabeledContent("Photos to show") { picker.labelsHidden().pickerStyle(.menu) }
            } else {
                picker.pickerStyle(.segmented)
            }
        }
    }

    private func photographs(_ views: InspectionImages) -> some View {
        let arrangement =
            size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return arrangement {
            if session.layout != .later {
                photo(views.first, title: pair.earlier.label, source: pair.first)
            }
            if session.layout != .earlier {
                photo(views.second, title: ConditionMoment.delivery.label, source: pair.second)
            }
        }
    }

    private func photo(_ image: InspectionPhoto, title: String, source: InspectionSource) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline).fixedSize(horizontal: false, vertical: true)
            Image(decorative: image.display(session.focus), scale: 1)
                .resizable().scaledToFit()
                .overlay {
                    GeometryReader { geometry in
                        Color.clear.contentShape(Rectangle()).onTapGesture { location in
                            guard geometry.size.width > 0, geometry.size.height > 0 else { return }
                            session.focus.tap(
                                x: location.x / geometry.size.width,
                                y: location.y / geometry.size.height)
                        }
                    }
                }
                .frame(maxHeight: 430)
                .accessibilityHidden(true)
            Text(source.sourceLabel).font(.subheadline)
            if let date = source.savedAt {
                Text(date, format: .dateTime.month().day().year().hour().minute().second().timeZone())
                    .font(.caption).foregroundStyle(HomerTheme.secondaryInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue(session.focus.label)
    }

    private var controls: some View {
        @Bindable var session = session
        let zoom = Picker("Zoom", selection: $session.focus.zoom) {
            ForEach(InspectionZoom.allCases) { level in Text(level.label).tag(level) }
        }
        return VStack(alignment: .leading, spacing: 10) {
            if size.isAccessibilitySize {
                LabeledContent("Zoom") { zoom.labelsHidden().pickerStyle(.menu) }
            } else {
                zoom.pickerStyle(.segmented)
            }
            ViewThatFits(in: .horizontal) {
                HStack {
                    areaMenu
                    Spacer()
                    reset
                }
                VStack(alignment: .leading) {
                    areaMenu
                    reset
                }
            }
            if session.focus.zoom != .whole {
                HStack {
                    ForEach(InspectionFocus.Direction.allCases, id: \.self) { direction in
                        Button {
                            session.focus.move(direction)
                        } label: {
                            Image(systemName: "arrow." + direction.label.lowercased())
                                .font(.system(size: 18, weight: .medium))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .disabled(!session.focus.canMove(direction))
                        .accessibilityLabel("Move view \(direction.label.lowercased())")
                        .accessibilityValue(session.focus.label)
                    }
                }
            }
            Text(
                "Tap a detail or choose an area to zoom both photos. The controls move by the same fraction of each frame. Angles can differ."
            ).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private var areaMenu: some View {
        Menu {
            ForEach(InspectionArea.allCases) { area in
                Button(area.label) { session.focus.select(area) }
            }
        } label: {
            Label(session.focus.label, systemImage: "square.grid.3x3")
                .frame(minHeight: 44)
        }.accessibilityLabel("Choose area").accessibilityValue(session.focus.label)
            .accessibilityIdentifier("compare.area")
    }

    private var reset: some View {
        Button("Reset view") {
            session.focus.reset()
            session.layout = .both
        }.frame(minHeight: 44)
            .disabled(session.focus.zoom == .whole && session.layout == .both)
            .accessibilityIdentifier("compare.reset")
    }

    private func suggestions(_ proxy: ScrollViewProxy) -> some View {
        @Bindable var session = session
        return VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: "Where to look", detail: pair.reminder)
            Text(
                "Homer can look for small areas that stand out in similar photos. It can miss marks and cannot determine damage or its cause."
            ).font(.subheadline)
            Toggle("I see the same piece, side and similar framing", isOn: $session.confirmed)
                .accessibilityIdentifier("compare.sameView")
            if session.working {
                ProgressView("Comparing on this device…")
            } else if let hint = session.hint {
                Text(hint.title).font(.headline)
                Text(hint.detail).font(.subheadline)
                if case .inspect(let areas) = hint {
                    ForEach(areas, id: \.self) { area in
                        Button {
                            session.layout = .both
                            session.focus.select(area)
                            proxy.scrollTo("photographs", anchor: .top)
                        } label: {
                            Label("Inspect " + area.label.lowercased(), systemImage: "plus.magnifyingglass")
                                .frame(minHeight: 44)
                        }.buttonStyle(.bordered)
                    }
                }
                Button("Hide suggestion") { session.confirmed = false }.frame(minHeight: 44)
            } else {
                Button("Check on this device") {
                    Task { await session.inspect(store: work.app.store, storage: work.app.captureBlobStore) }
                }
                .buttonStyle(HomerPrimaryButtonStyle())
                .disabled(!session.confirmed)
                .accessibilityIdentifier("compare.inspect")
            }
        }
    }
}
