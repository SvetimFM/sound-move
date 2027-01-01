import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

private struct CrewFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }.suggestedFileName("Private crew log.pdf")
    }
}

private struct CurrentCrewCopy<Content: View>: View {
    let work: MoveWorkspace
    let series: CrewSeries
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if series.matches(work.board), work.app.household?.id == series.householdID {
                    content()
                } else {
                    ContentUnavailableView(
                        "Crew log changed", systemImage: "clock",
                        description: Text("Close this preview and review the current log before sharing."))
                }
            }
            .privacySensitive()
            .homerScreen()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { TruckGuideShortcut() }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

struct CrewRequestView: View {
    let work: MoveWorkspace
    let series: CrewSeries
    let review: CrewReview
    @State private var options = CrewDisclosure()
    var body: some View {
        CurrentCrewCopy(work: work, series: series, title: "Itemization request") {
            Form {
                Section {
                    Toggle("My observed totals", isOn: $options.observed).accessibilityIdentifier("crew.share.observed")
                    if review.hasBill {
                        Toggle("Figures from the bill", isOn: $options.billed).accessibilityIdentifier(
                            "crew.share.billed")
                    }
                    if review.time != nil {
                        Toggle("Time comparison and any calculated price", isOn: $options.comparison)
                            .accessibilityIdentifier("crew.share.comparison")
                    }
                } header: {
                    Text("Include in this request")
                } footer: {
                    Text(
                        "Names, addresses, exact clock times and other logs stay out. Review the text below before sending it yourself."
                    )
                }
                Section("Draft") {
                    Text(review.request(options)).textSelection(.enabled).accessibilityIdentifier("crew.draft")
                    ShareLink(item: review.request(options)) {
                        Label("Share this text", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                    }
                }
            }.scrollContentBackground(.hidden)
        }
    }
}

struct CrewPaperView: View {
    let work: MoveWorkspace
    let series: CrewSeries
    let review: CrewReview
    @State private var file: CrewFile?
    @State private var failure = false
    @State private var reviewed = false
    var body: some View {
        CurrentCrewCopy(work: work, series: series, title: "One private log") {
            if let file {
                VStack(alignment: .leading, spacing: 10) {
                    InMemoryPDF(data: file.data, page: 1)
                    Text(
                        "Includes times, earlier readings and entered prices. A copy you share or save remains outside this app."
                    ).font(.footnote).padding(.horizontal)
                    Toggle("I checked the pages and recipients", isOn: $reviewed).padding(.horizontal)
                        .accessibilityIdentifier("crew.pages")
                    if reviewed {
                        ShareLink(item: file, preview: SharePreview("Private crew log")) {
                            Label("Share or print this copy", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                        }.padding(.horizontal)
                    }
                }.padding(.bottom)
            } else if failure {
                ContentUnavailableView(
                    "Couldn’t prepare the pages", systemImage: "doc",
                    description: Text("Return to the log and check the entries."))
            } else {
                ProgressView("Preparing pages…").task {
                    do {
                        try work.refresh()
                        guard series.matches(work.board) else { return }
                        let data = try await CrewPDF.prepare(review)
                        try Task.checkCancellation()
                        try work.refresh()
                        guard series.matches(work.board), work.app.household?.id == series.householdID else { return }
                        file = CrewFile(data: data)
                    } catch {
                        if !Task.isCancelled { failure = true }
                    }
                }
            }
        }
    }
}
