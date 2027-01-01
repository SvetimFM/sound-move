import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// One presentation owns one immutable payload. The activity controller
/// receives PDF bytes on request, never a global URL another window can
/// overwrite. Files an activity chooses to keep belong to that activity.
struct HelperShare: Identifiable {
    let id = UUID()
    enum Payload {
        case text(String)
        case pdf(Data, name: String)
    }
    let payload: Payload
}

struct HelperActivity: UIViewControllerRepresentable {
    let share: HelperShare
    let finished: @MainActor () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller: UIActivityViewController
        switch share.payload {
        case .text(let text):
            controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        case .pdf(let bytes, let name):
            let type = UTType.pdf.identifier
            let provider = NSItemProvider()
            provider.suggestedName = name
            provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { send in
                send(bytes, nil)
                return nil
            }
            let configuration = UIActivityItemsConfiguration(itemProviders: [provider])
            controller = UIActivityViewController(activityItemsConfiguration: configuration)
        }
        let done = finished
        controller.completionWithItemsHandler = { _, _, _, _ in
            Task { @MainActor in done() }
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
