import HomerDomain
import SwiftUI
import UIKit

/// No app launch, authentication, mailbox, network or household write.
/// Read every provider in turn, then publish the batch on an explicit tap.
final class ShareViewController: UIViewController {
    private enum Input {
        case provider(NSItemProvider, ShareFormat, String)
        case plain(String)
    }
    private var inputs: [Input] = []
    private var batch: SharePreparation?
    private var loading: Progress?
    private let panel = SharePanelState()
    private var finished = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        preferredContentSize = CGSize(width: 440, height: 600)
        let host = UIHostingController(rootView: SharePanel(state: panel, keep: { [weak self] in self?.publish() },
                                                           cancel: { [weak self] in self?.cancel() }))
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
        do { try prepare() }
        catch { fail(error) }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if !finished && (isBeingDismissed || parent?.isBeingDismissed == true) { cancel() }
    }

    private func prepare() throws {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem],
              (1...SharePreparation.maximumItems).contains(items.count) else { throw ShareError.count }
        for item in items {
            let providers = item.attachments ?? []
            if providers.isEmpty {
                guard let text = item.attributedContentText?.string, !text.isEmpty else { throw ShareError.unsupported }
                guard text.utf8.prefix(MessageBody.textLimit + 1).count <= MessageBody.textLimit else { throw ShareError.limit }
                inputs.append(.plain(text))
            }
            for provider in providers {
                guard inputs.count < SharePreparation.maximumItems else { throw ShareError.count }
                guard let choice = ShareFormat.choose(provider.registeredTypeIdentifiers) else { throw ShareError.unsupported }
                inputs.append(.provider(provider, choice.format, choice.identifier))
            }
        }
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedQueue.appGroupIdentifier)
        else { throw ShareError.unavailable }
        panel.count = inputs.count
        batch = try SharePreparation(root: root.appendingPathComponent(SharedQueue.directoryName, isDirectory: true),
                                     count: inputs.count)
        loadNext()
    }

    private func loadNext() {
        guard let batch, !finished else { return }
        let index = panel.items.count
        if index == inputs.count {
            inputs.removeAll()
            loading = nil
            panel.ready = true
            return
        }
        switch inputs[index] {
        case .plain(let text):
            Task { [weak self] in
                let result = await Task.detached(priority: .userInitiated) { Result { try batch.add(text: text) } }.value
                self?.received(result, index: index)
            }
        case .provider(let provider, let format, let identifier):
            loading = provider.loadFileRepresentation(forTypeIdentifier: identifier) { [weak self] file, error in
                guard let file, error == nil else {
                    Task { @MainActor [weak self] in self?.trySelection(at: index) }
                    return
                }
                // The OS reclaims this provider URL when the callback returns.
                let result = Result { try batch.add(file: file, format: format, identifier: identifier) }
                Task { @MainActor [weak self] in self?.received(result, index: index) }
            }
        }
    }

    private func trySelection(at index: Int) {
        guard !finished, let batch, inputs.indices.contains(index), panel.items.count == index else { return }
        guard case .provider(let provider, .text, _) = inputs[index], provider.canLoadObject(ofClass: NSString.self)
        else { fail(ShareError.unavailable); return }
        loading = provider.loadObject(ofClass: NSString.self) { [weak self] item, error in
            let result = Result {
                guard let value = item as? String, error == nil else { throw ShareError.unavailable }
                return try batch.add(text: value)
            }
            Task { @MainActor [weak self] in self?.received(result, index: index) }
        }
    }

    private func received(_ result: Result<SharePreparation.Summary, Error>, index: Int) {
        guard !finished, panel.problem == nil, panel.items.count == index else { return }
        switch result {
        case .success(let summary):
            panel.items.append(summary)
            loadNext()
        case .failure(let error): fail(error)
        }
    }

    private func fail(_ error: Error) {
        panel.ready = false
        panel.problem = (error as? MessageInputError)?.errorDescription ??
            (error as? ShareError)?.errorDescription ?? ShareError.unavailable.errorDescription
        loading?.cancel()
        inputs.removeAll()
        panel.items.removeAll()
        batch?.cancel()
        batch = nil
    }

    private func cancel() {
        guard !finished else { return }
        finished = true
        loading?.cancel()
        if let batch { Task.detached(priority: .utility) { batch.cancel() } }
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }

    private func publish() {
        guard !finished, panel.ready, let batch else { return }
        do {
            try batch.publish()
            finished = true
            extensionContext?.completeRequest(returningItems: nil)
        } catch { fail(error) }
    }
}

@MainActor @Observable
private final class SharePanelState {
    var count = 0
    var items: [SharePreparation.Summary] = []
    var ready = false
    var problem: String?
}

private struct SharePanel: View {
    let state: SharePanelState
    let keep: () -> Void
    let cancel: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                if let problem = state.problem {
                    Section {
                        Text("Nothing added").font(.headline)
                        Text(problem)
                        Text("You can also paste selected lines in Sound Move.").foregroundStyle(.secondary)
                    }
                } else if state.ready {
                    Section {
                        Text("Keep for review?").font(.title2.bold())
                        Text("Open Sound Move to choose a move for each copy. No terms, payments or dates change here.")
                    }
                    ForEach(Array(state.items.enumerated()), id: \.offset) { index, item in
                        Section("Item \(index + 1) of \(state.count)") {
                            switch item {
                            case .pdf(let size):
                                Label("PDF · " + ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file),
                                      systemImage: "doc")
                                Text("The whole PDF will be kept on this device until you add or discard it.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            case .message(let message):
                                Label(message.source.title, systemImage: "text.bubble")
                                Text("Only the lines and word matches shown here go to Sound Move’s inbox. Remove private details at the source before sharing.")
                                    .font(.subheadline)
                                ForEach(message.terms) { row in
                                    Text(verbatim: "\(row.line) · \(row.display)").privacySensitive()
                                }
                                if !message.topics.isEmpty {
                                    Text("Words to check").font(.headline)
                                    Text(PaymentGuide.limits).font(.subheadline)
                                    ForEach(message.topics, id: \.self) { topic in Text(topic.name).privacySensitive() }
                                } else if message.terms.isEmpty {
                                    Text("No recognized terms or phrases. Check the original or enter details manually.")
                                }
                                Text("Original text, headers, HTML and email attachments are left out. Share PDFs separately. Message copies expire after seven days when Homer checks the inbox.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    ProgressView("Preparing item \(state.items.count + 1) of \(max(1, state.count))…")
                }
            }
            .navigationTitle("Sound Move")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(state.problem == nil ? "Cancel" : "Close", action: cancel) }
                if state.ready {
                    ToolbarItem(placement: .confirmationAction) { Button("Keep", action: keep) }
                }
            }
        }
    }
}
