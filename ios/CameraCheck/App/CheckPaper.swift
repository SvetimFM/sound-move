import HomerData
import HomerDomain
import SwiftUI

struct CheckPaper: View {
    enum Kind {
        case photo, list, pair
        var title: String {
            switch self {
            case .photo: "Take a picture"
            case .list: "Read one list"
            case .pair: "Scan two pages"
            }
        }
        var guide: String {
            switch self {
            case .photo: "Place a test page upright. Take a picture and check which edge is at the top. Repeat after rotating the device."
            case .list: "Pick the language on the page. Scan only the six lines on page 2 or 3, including the sample code. Keep the edges in view."
            case .pair: "Scan practice pickup first, then delivery, in a single scan. Tap Save in the scanner to return both pages here for a temporary check."
            }
        }
    }
    private enum Output {
        case image(CGImage), inventory(PracticeReading), pdf(CameraExercises.Pair)
    }
    private typealias Trial = CameraTrial<Output>
    let kind: Kind
    @Environment(\.scenePhase) private var activity
    @State private var sheet = PracticeReading.Sheet.english
    @State private var trial = Trial()
    @State private var job: Task<Void, Never>?
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        CheckPage(title: kind.title, guide: kind.guide) {
            #if targetEnvironment(simulator)
            Text("Use a physical device for this exercise.")
            #else
            if kind != .photo && !DocumentCameraSheet.supported {
                Reading(title: "Document camera unavailable", value: "Try a different device, or run the four examples.", warning: true)
            } else {
                switch trial.state {
                case .idle, .opening:
                    ready
                case .preparing:
                    ProgressView("Checking the scan…")
                    Button("Cancel check") { clear() }.frame(minHeight: 44)
                case .failed(let message):
                    Reading(title: "No result", value: message, warning: true)
                        .accessibilityFocused($focused).onAppear { focused = true }
                    ready
                case .result(let output):
                    Text("Check by hand").font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($focused).onAppear { focused = true }
                    result(output)
                    CheckButton(title: "Clear and try again", icon: "arrow.clockwise", action: clear)
                }
            }
            #endif
        }
        .fullScreenCover(item: presentation) { ticket in
            if kind == .photo {
                CameraCaptureView { bytes in photo(bytes, ticket) }.interactiveDismissDisabled()
            } else {
                DocumentCameraSheet { outcome in paper(outcome, ticket) }
            }
        }
        .onChange(of: activity) { _, next in if next == .background { clear() } }
        // Presenting the full-screen camera may hide this view.
        .onDisappear { if trial.camera == nil { clear() } }
    }

    private var presentation: Binding<Trial.Ticket?> {
        let ticket = trial.camera
        return Binding(get: { trial.camera }, set: { value in
            if value == nil, let ticket, trial.camera == ticket { clear() }
        })
    }

    @ViewBuilder private var ready: some View {
        if kind == .list {
            Picker("Page language", selection: $sheet) {
                ForEach(PracticeReading.Sheet.allCases) { choice in Text(choice.rawValue).tag(choice) }
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)
            Text(sheet == .english ? "Use page 2." : "Use page 3.")
        }
        CheckButton(title: kind == .photo ? "Open camera" : "Open document camera", icon: "camera") {
            focused = false
            trial.begin(active: activity == .active)
        }.disabled(trial.ticket != nil)
    }

    @ViewBuilder private func result(_ output: Output) -> some View {
        switch output {
        case .image(let image):
            Text("Did the text stay upright? Can you see all four corners?")
            preview(image, "Temporary picture. Check the top edge against the original.")
        case .inventory(let read):
            Text("Expected five item lines. The two chair entries should stay separate. Check that the sample code stayed out.")
            ForEach(read.matches) { row in
                let count = row.expected.map { "\($0) " } ?? ""
                Reading(title: "\(row.id + 1) · \(count)\(row.word)", value: row.message, warning: !row.matches)
            }
            if !read.expectedOrder {
                Reading(title: "Check the order", value: "The six printed lines didn’t come through in the expected positions.", warning: true)
            }
            Reading(title: "Other lines", value: "\(read.omitted) omitted · \(read.unrecognized) unrecognized",
                    warning: read.omitted != 1 || read.unrecognized != 0)
            Text("One omission is expected. A count alone can’t identify the omitted line. Unrecognized text is hidden.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        case .pdf(let pages):
            Text("The PDF opened. Compare the headings and amounts on both pages. Look for a swapped or clipped edge.")
            Reading(title: "First page", value: "Expect pickup and $240.00 requested.")
            preview(pages.first, "First page of the temporary PDF")
            Reading(title: "Second page", value: "Expect delivery and $100.00 paid.")
            preview(pages.second, "Second page of the temporary PDF")
        }
    }

    private func preview(_ image: CGImage, _ label: String) -> some View {
        Image(image, scale: 1, label: Text(label)).resizable().scaledToFit()
            .frame(maxWidth: .infinity).background(.white)
    }

    private func photo(_ bytes: Data?, _ ticket: Trial.Ticket) {
        guard trial.camera == ticket else { return }
        guard let bytes else {
            trial.fail("No picture returned. You can try again when the camera is available.", for: ticket)
            return
        }
        prepare(ticket) { .image(try await InspectionPhoto.forCounting(bytes).image) }
    }

    private func paper(_ outcome: DocumentCameraSheet.Outcome, _ ticket: Trial.Ticket) {
        guard trial.camera == ticket else { return }
        switch outcome {
        case .cancelled: clear()
        case .failed(let problem): trial.fail(message(problem), for: ticket)
        case .scanned(let batch):
            let choice = sheet
            prepare(ticket) {
                if kind == .list {
                    let page = try await batch.inventory()
                    return .inventory(try await CameraExercises.inventory(page, sheet: choice))
                }
                let pages = try await batch.paperwork(remaining: 2)
                return .pdf(try await CameraExercises.paperwork(pages))
            }
        }
    }

    private func prepare(_ ticket: Trial.Ticket, work: @escaping @MainActor () async throws -> Output) {
        guard trial.prepare(ticket) else { return }
        job = Task { @MainActor in
            defer { if !Task.isCancelled { job = nil } }
            do {
                let output = try await work()
                guard !Task.isCancelled, activity != .background else { return }
                trial.receive(output, for: ticket)
            } catch {
                guard !Task.isCancelled, activity != .background else { return }
                trial.fail(message(error), for: ticket)
            }
        }
    }

    private func message(_ error: Error) -> String {
        if let issue = error as? DocumentCameraIssue {
            switch issue {
            case .unavailable: return "The document camera is unavailable on this device."
            case .denied: return "Camera access is off. You can allow Camera Check in Settings."
            case .restricted: return "This device restricts camera use."
            case .interrupted: return "The scan stopped. Try again when the camera is available."
            case .onePage: return "Scan exactly one practice list."
            case .remaining: return "Scan just the two practice pages together."
            case .missing: return "A page couldn’t be read. Try again with the entire page visible."
            }
        }
        if let issue = error as? PrintedListIssue {
            switch issue {
            case .unavailable: return "Apple Vision couldn’t read the page on this device."
            case .timeout: return "The read timed out. Try again in better light."
            case .busy: return "An earlier read is still finishing. Try again shortly."
            default: return "No clear item lines. Scan the practice list in even light."
            }
        }
        if kind == .pair { return "Couldn’t check both pages. Scan pickup and delivery together." }
        return "Couldn’t open the picture. Try a clear, well-lit page."
    }

    private func clear() {
        job?.cancel()
        job = nil
        trial.clear()
        focused = false
    }
}
