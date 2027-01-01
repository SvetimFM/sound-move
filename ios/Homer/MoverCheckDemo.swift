#if DEBUG
import Foundation
import HomerDomain
import SwiftUI

/// DEBUG only. Opens the mover check in one state, for screenshots and for
/// filming the running app:
///
///     --homer-mover-check=<state>  [--homer-spanish] [--homer-mover-scroll=<section>]
///
/// States: start, paste, number, sent, running, hostile, careful, honest, approved,
/// not-found, no-answer, no-number, offline, paused.
/// `hostile` uses the helper that believes everything. `careful` doesn't.
/// Sections: stopped, record, flags, ask, steps, footer.
/// Add --homer-fake-gateway for the sample service. Without it the practice
/// states go to the real one, as a person's own tap would.
/// `running` also needs --homer-mover-hold, and `offline` --homer-mover-offline.
enum MoverCheckDemo: String {
    case start, paste, number, sent, running, hostile, careful, honest, approved, offline, paused
    case notFound = "not-found", noAnswer = "no-answer", noNumber = "no-number"

    private static func value(_ flag: String) -> String? {
        ProcessInfo.processInfo.arguments.first { $0.hasPrefix(flag + "=") }.map { String($0.dropFirst(flag.count + 1)) }
    }
    static var current: MoverCheckDemo? { value("--homer-mover-check").flatMap(Self.init(rawValue:)) }
    static var spanish: Bool { ProcessInfo.processInfo.arguments.contains("--homer-spanish") }

    @MainActor func open(_ session: MoverCheckSession, _ app: AppEnvironment, spanish: Bool) {
        let bad: PracticePaper = spanish ? .hostileSpanish : .hostile
        let request: MoverCheckRequest? = switch self {
        case .running, .hostile, .offline, .paused: try? .init(practice: bad, gullible: true)
        case .careful: try? .init(practice: bad, gullible: false)
        case .honest: try? .init(practice: .honest, gullible: false)
        case .approved: (try? MoverCheckRequest(practice: .honest, gullible: false))?.approving(cents: 30_000)
        case .notFound: try? .init(number: "7654321")
        case .noAnswer: try? .init(pasted: "Example Movers\nUSDOT 7000000\nTotal: $2,400")
        case .noNumber: try? .init(pasted: "Example Movers\nTotal: $2,400\nPay by credit card at delivery.")
        case .sent: try? .init(pasted: Self.letter)
        case .start, .paste, .number: nil
        }
        switch self {
        case .start: return
        case .paste: session.show(.paste)
        case .number: session.show(.number(adding: nil))
        case .sent: if let request { session.show(.ready(request)) }
        case .paused:
            if let settings = app.onlineSettings, !settings.paused { try? app.updatePause(true, from: settings) }
            fallthrough
        default: if let request { session.check(request, with: app) }
        }
    }

    /// Invented. Shows an address, a phone and a gate code staying behind.
    private static let letter = """
        Example Movers LLC, USDOT 7000000
        Pickup at 1200 Pine Street, Seattle
        Your gate code is 4821
        Call our dispatcher at 206-555-0177
        Total: $2,400.00, nonbinding
        A $400 deposit by Zelle to 206-555-0177 holds your date.
        """

    @MainActor static func scroll(_ proxy: ScrollViewProxy, stage: String) async {
        guard stage == "receipt", let section = value("--homer-mover-scroll") else { return }
        try? await Task.sleep(for: .milliseconds(900))
        withAnimation(.easeInOut(duration: 0.8)) { proxy.scrollTo(section, anchor: .top) }
    }
}
#endif
