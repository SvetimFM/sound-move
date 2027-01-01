import SwiftUI

// Every page that opens over another one goes through here, never straight to `sheet` or `fullScreenCover`.
//
// On iOS 26, a page opened from a button inside a page that was itself opened starts over as soon as it
// shows a menu or asks a question, and what was typed on it is gone. iOS 27 doesn't do this. Opened from
// the root of the page below it, it keeps its place on both. So each opened page has a host at its root,
// and whatever opens next, however deep the button sits, is opened by that host.

extension View {
    func openSheet<Opened: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Opened
    ) -> some View {
        modifier(PageOpener(item: OnlyPage.binding(isPresented), cover: false, onDismiss: onDismiss) { _ in content() })
    }

    func openSheet<Item: Identifiable, Opened: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Opened
    ) -> some View {
        modifier(PageOpener(item: item, cover: false, onDismiss: onDismiss, page: content))
    }

    func openCover<Opened: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Opened
    ) -> some View {
        modifier(PageOpener(item: OnlyPage.binding(isPresented), cover: true, onDismiss: onDismiss) { _ in content() })
    }

    func openCover<Item: Identifiable, Opened: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Opened
    ) -> some View {
        modifier(PageOpener(item: item, cover: true, onDismiss: onDismiss, page: content))
    }
}

private struct OnlyPage: Identifiable {
    let id = 0

    static func binding(_ open: Binding<Bool>) -> Binding<OnlyPage?> {
        Binding(get: { open.wrappedValue ? OnlyPage() : nil }, set: { open.wrappedValue = $0 != nil })
    }
}

extension EnvironmentValues {
    /// Empty on the app's first screen, which opens its pages itself.
    @Entry fileprivate var pageHost: PageHost?
}

/// Shows one page at a time. A page asked for while another is closing waits for it.
@MainActor @Observable private final class PageHost {
    @MainActor @Observable final class Page: Identifiable {
        let cover: Bool
        var content: () -> AnyView
        @ObservationIgnored var clear: () -> Void = {}
        @ObservationIgnored var onDismiss: (() -> Void)?

        init(cover: Bool, content: @escaping () -> AnyView) {
            self.cover = cover
            self.content = content
        }
    }

    private(set) var shown: Page?
    @ObservationIgnored private var closing: Page?
    @ObservationIgnored private var next: Page?

    func open(_ page: Page) {
        if shown == nil, closing == nil { shown = page } else { next = page }
    }

    func close(_ page: Page) {
        if next === page { next = nil }
        guard shown === page else { return }
        closing = page
        shown = nil
        // A page closed before it had opened never says it's gone.
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if closing === page { closed() }
        }
    }

    func closed() {
        guard let page = closing else { return }
        closing = nil
        page.onDismiss?()
        guard let waiting = next else { return }
        next = nil
        shown = waiting
    }

    func slot(cover: Bool) -> Binding<Page?> {
        Binding {
            self.shown?.cover == cover ? self.shown : nil
        } set: { page in
            guard page == nil, let shown = self.shown, shown.cover == cover else { return }
            self.close(shown)
            shown.clear()
        }
    }
}

private struct HostedPage<Opened: View>: View {
    @State private var host = PageHost()
    let page: Opened

    var body: some View {
        page
            .environment(\.pageHost, host)
            .tint(HomerTheme.accent)
            .sheet(item: host.slot(cover: false), onDismiss: host.closed) { NextPage(page: $0) }
            .fullScreenCover(item: host.slot(cover: true), onDismiss: host.closed) { NextPage(page: $0) }
    }
}

private struct NextPage: View {
    let page: PageHost.Page
    var body: some View { HostedPage(page: page.content()) }
}

private struct PageOpener<Item: Identifiable, Opened: View>: ViewModifier {
    @Environment(\.pageHost) private var host
    @Environment(\.locale) private var locale
    @Binding var item: Item?
    let cover: Bool
    let onDismiss: (() -> Void)?
    let page: (Item) -> Opened
    @State private var opened: PageHost.Page?

    func body(content: Content) -> some View {
        if let host {
            // Like a sheet, the opened page follows what the page below it knows.
            let _ = refresh()
            content.onChange(of: item?.id, initial: true) { _, _ in follow(host) }
        } else if cover {
            content.fullScreenCover(item: $item, onDismiss: onDismiss) { HostedPage(page: page($0)) }
        } else {
            content.sheet(item: $item, onDismiss: onDismiss) { HostedPage(page: page($0)) }
        }
    }

    private func drawn(_ item: Item) -> () -> AnyView {
        { AnyView(page(item).environment(\.locale, locale)) }
    }

    private func refresh() {
        guard let opened, let item else { return }
        opened.content = drawn(item)
        opened.onDismiss = onDismiss
    }

    private func follow(_ host: PageHost) {
        if let opened { host.close(opened) }
        opened = nil
        guard let item else { return }
        let id = item.id
        let next = PageHost.Page(cover: cover, content: drawn(item))
        next.onDismiss = onDismiss
        next.clear = { if self.item?.id == id { self.item = nil } }
        opened = next
        host.open(next)
    }
}
