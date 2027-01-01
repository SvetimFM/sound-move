import HomerContracts
import HomerDomain
import SwiftUI

/// The lookup is available before setup and from a private move. Neither
/// entry point passes in any household values or a save callback.
struct CleanoutButton: View {
    var spanish = false
    @State private var showing = false
    @AccessibilityFocusState private var entry: Bool

    var body: some View {
        Button {
            showing = true
        } label: {
            Label {
                Text(verbatim: CleanoutDirectory(spanish: spanish)[.open])
            } icon: {
                Image(systemName: "paintbrush")
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier("cleanout.open")
        .accessibilityFocused($entry)
        .openCover(isPresented: $showing, onDismiss: { entry = true }) {
            CleanoutView(spanish: spanish)
        }
    }
}

struct CleanoutView: View {
    private typealias Check = HouseholdCleanout
    private typealias Directory = CleanoutDirectory
    private typealias Key = Directory.Key
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var size
    @AccessibilityFocusState private var heading: Bool
    @State private var session: Check
    @State private var today: CalendarDate?
    @State private var previewing = false

    init(spanish: Bool) {
        let day = Check.seattleDay()
        _session = State(initialValue: Check(spanish: spanish, today: day))
        _today = State(initialValue: day)
    }

    private var sticky: Bool { !size.isAccessibilitySize && height != .compact }
    private var locale: Locale { Locale(identifier: session.spanish ? "es_MX" : "en_US") }
    private var copy: Directory { session.words }
    private func text(_ key: Key) -> Text { Text(verbatim: copy[key]) }
    private func alternate(_ value: String) -> Text {
        var phrase = AttributedString(value)
        phrase.languageIdentifier = session.spanish ? "en" : "es"
        return Text(phrase)
    }
    private func title(_ key: Key) -> some View {
        text(key).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
    }
    private func note(_ key: Key) -> some View {
        text(key).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }
    private func refresh() { today = Check.seattleDay() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    VStack(alignment: .leading, spacing: 4) {
                        text(.place).font(.headline).foregroundStyle(HomerTheme.secondaryInk)
                        text(session.reviewing ? .group : .title)
                            .font(HomerTheme.display).accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
                    }
                    alert
                    help
                    if session.reviewing { options } else { choices }
                    if !sticky { primary }
                    if !session.reviewing || !session.products(.county).isEmpty || !session.products(.ask).isEmpty {
                        home
                    }
                    prompt
                    note(.household)
                    references
                    if session.reviewing { preview }
                    if !session.selected.isEmpty {
                        Button {
                            refresh()
                            session.clear(today: today)
                            previewing = false
                            heading = true
                        } label: {
                            text(.reset).frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("cleanout.reset")
                    }
                }
                .homerContent()
                .multilineTextAlignment(.leading)
            }
            .id(session.reviewing)
            .onAppear {
                refresh()
                heading = true
            }
            .onChange(of: session.reviewing) { _, _ in
                refresh()
                previewing = false
                heading = true
            }
            .safeAreaInset(edge: .bottom) {
                if sticky { primary.homerContent().background(HomerTheme.canvas) }
            }
            .homerScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        text(.close)
                    }
                    .accessibilityIdentifier("cleanout.close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        session.changeLanguage()
                    } label: {
                        alternate(copy[.lang])
                    }
                    .accessibilityIdentifier("cleanout.language")
                }
            }
        }
        .environment(\.locale, locale)
        .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refresh() }
        .background {
            // Seattle midnight can occur while the phone is in a different zone.
            TimelineView(.everyMinute) { point in
                Color.clear.onChange(of: point.date) { _, _ in refresh() }
            }
        }
    }

    private var alert: some View {
        VStack(alignment: .leading, spacing: 6) {
            text(.emergency).font(.headline).foregroundStyle(HomerTheme.danger)
            text(.urgent)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cleanout.urgent")
    }
    private var help: some View {
        VStack(alignment: .leading, spacing: 4) {
            text(.help).font(.headline)
            phone(.county)
            note(.hours)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(HomerTheme.Space.inset)
        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
    }

    @ViewBuilder private func phone(_ key: Key) -> some View {
        if let number = Directory.phones[key],
            let url = URL(string: "tel:+1" + number.filter(\.isNumber))
        {
            Link(destination: url) {
                Label {
                    Text(verbatim: number).font(.title3.weight(.semibold)).monospacedDigit()
                } icon: {
                    Image(systemName: "phone")
                }.frame(minHeight: 44)
            }
            .accessibilityLabel(Text(verbatim: copy[key == .county ? .help : key] + " · " + number))
            .accessibilityIdentifier("cleanout.call." + key.rawValue)
        }
    }
    @ViewBuilder private func link(_ key: Key, item: Directory.Product? = nil) -> some View {
        if let raw = item?.source ?? Directory.links[key], let url = URL(string: raw), url.scheme == "https" {
            Link(destination: url) {
                Label {
                    text(key)
                } icon: {
                    Image(systemName: "arrow.up.right")
                }
                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
            }
            .accessibilityLabel(Text(verbatim: copy[key] + (item.map { " · " + copy[$0.label] } ?? "")))
            .accessibilityIdentifier("cleanout.source." + (item?.id.rawValue ?? key.rawValue))
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 8) {
            title(.prompt)
            note(.pick)
            ForEach(Directory.products) { product in
                let id = product.id
                Toggle(
                    isOn: Binding(
                        get: { session.selected.contains(id) },
                        set: { value in if session.selected.contains(id) != value { session.toggle(id) } }
                    )
                ) {
                    Text(verbatim: copy[product.label]).fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("cleanout.pick." + id.rawValue)
                Divider()
            }
        }
    }

    private var primary: some View {
        Button {
            if session.reviewing { session.edit() } else { session.review() }
        } label: {
            if session.reviewing {
                text(.choose)
            } else {
                Text(verbatim: "\(copy[.review]) · \(session.selected.count)")
            }
        }
        .buttonStyle(HomerPrimaryButtonStyle())
        .disabled(session.selected.isEmpty)
        .accessibilityIdentifier(session.reviewing ? "cleanout.edit" : "cleanout.review")
    }

    private var home: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                text(.access)
                text(.excludes)
                link(.locations)
            }
            .padding(.vertical, 8)
        } label: {
            text(.home).font(.headline).frame(minHeight: 44)
        }
    }
    private var prompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            title(.say)
            text(.script).textSelection(.enabled)
            DisclosureGroup {
                alternate(Directory(spanish: !session.spanish)[.script])
                    .textSelection(.enabled).padding(.vertical, 8)
            } label: {
                text(.interpreter).frame(minHeight: 44)
            }
        }
    }

    private var references: some View {
        VStack(alignment: .leading, spacing: 6) {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    text(.notes)
                    text(.instructions)
                    link(.products)
                    link(.locations)
                    link(.station)
                    link(.mobile)
                    link(.fire)
                    link(.warningSigns)
                    link(.spill)
                    link(.carrier)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                text(.references).frame(minHeight: 44)
            }
            Text(verbatim: copy[.checked] + " · " + session.display(Directory.checked))
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    @ViewBuilder private var options: some View {
        ForEach(Check.Route.allCases, id: \.self) { group in
            let items = session.products(group)
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    title(group.title)
                    if group == .county {
                        if session.mixed { text(.alt).font(.headline) }
                        note(.locationsIntro)
                    }
                    ForEach(items) { product in
                        Text(verbatim: copy[product.label]).font(.headline).accessibilityAddTraits(.isHeader)
                        if group == .other {
                            link(product.path)
                            phone(product.path)
                        }
                        Text(verbatim: copy[product.guidance])
                        link(.rule, item: product)
                        Divider()
                    }
                }
            }
        }
        if let schedule = session.schedule(today: today) { trip(schedule) }
    }

    private func trip(_ schedule: Check.Schedule) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            title(.when)
            note(.timing)
            if let today, Check.current(today) {
                picker(today)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { dateButtons.fixedSize() }
                    VStack(alignment: .leading, spacing: 0) { dateButtons }
                }
            }
            switch schedule {
            case .unavailable(let key):
                text(key).font(.headline).accessibilityIdentifier("cleanout.unavailable")
            case .posted(let day, let visits):
                Text(verbatim: session.display(day))
                    .font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("cleanout.day")
                ForEach(visits) { visit in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(verbatim: visit.site.name).font(.headline)
                        Text(verbatim: visit.site.address)
                        text(visit.hours).font(.body.weight(.semibold))
                        if let next = session.alternative(visit) {
                            Text(verbatim: next).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("cleanout.site." + visit.id)
                    Divider()
                }
            }
            note(.queue)
            text(.correction)
            link(.locations)
            link(.station)
            link(.mobile)
        }
    }

    @ViewBuilder private func picker(_ today: CalendarDate) -> some View {
        if let calendar = Check.seattle, let first = Check.noon(today), let last = Check.noon(Directory.reviewBy),
            let day = session.day, Check.current(day), let chosen = Check.noon(day), chosen >= first, chosen <= last
        {
            DatePicker(
                selection: Binding(get: { chosen }, set: { session.choose(Check.seattleDay($0)) }),
                in: first...last, displayedComponents: .date
            ) {
                text(.date)
            }
            .environment(\.timeZone, calendar.timeZone)
            .environment(\.calendar, calendar)
            .accessibilityIdentifier("cleanout.date")
        }
    }
    @ViewBuilder private var dateButtons: some View {
        shift(.earlier, -1)
        Button {
            refresh()
            session.choose(today)
        } label: {
            text(.today).frame(minHeight: 44)
        }
        .accessibilityIdentifier("cleanout.today")
        shift(.later, 1)
    }
    private func shift(_ key: Key, _ delta: Int) -> some View {
        Button {
            refresh()
            if let day = session.shifted(delta, today: today) { session.choose(day) }
        } label: {
            text(key).frame(minHeight: 44)
        }
        .disabled(session.shifted(delta, today: today) == nil)
        .accessibilityIdentifier("cleanout." + key.rawValue)
    }

    private var preview: some View {
        DisclosureGroup(isExpanded: $previewing) {
            if previewing, let report = session.report(today: today) {
                VStack(alignment: .leading, spacing: 12) {
                    note(.sharePrivacy)
                    Text(verbatim: report).textSelection(.enabled)
                    ShareLink(item: report) {
                        Label {
                            text(.share)
                        } icon: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .accessibilityIdentifier("cleanout.share")
                }
            }
        } label: {
            text(.sharePreview).font(.headline).frame(minHeight: 44)
        }
    }
}
