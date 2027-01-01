import SwiftUI
import UniformTypeIdentifiers

/// Only the public PDFs bundled in this build can be exported here.
/// A household URL or a filled copy cannot become a BlankGuide.
struct BlankGuide: Transferable {
    enum Paper: String {
        case phone = "Moving day - Seattle"
        case english = "Homer Seattle - EN"
        case spanish = "Homer Seattle - ES"
        case renter = "Rent help - Seattle and King County"
    }

    private let url: URL

    init?(_ paper: Paper) {
        guard let file = Bundle.main.url(forResource: paper.rawValue, withExtension: "pdf") else { return nil }
        self.url = file
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) {
            SentTransferredFile($0.url)
        }
    }
}

struct PaperGuide: View {
    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                Text("Six moving-day problems. No personal details.")
                    .font(.subheadline)
                Text("Seis problemas el día de la mudanza. Sin datos personales.")
                    .font(.subheadline)
                    .environment(\.locale, Locale(identifier: "es_US"))
                phone
                Divider()
                Text("Print or save a blank PDF for the truck, inventory, quotes and issues. It includes no details of your move.")
                    .font(.subheadline)
                Text("On a spare worksheet, type a word on a line and an X in a square. Save a copy and reopen it in the reader you’ll use. If either is missing, use paper. Keep filled copies private.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("move.paper-check-EN")
                link("EN", title: "English · Save or print")
                Divider()
                Text("Imprima o guarde el PDF en blanco para la entrega, el inventario, las ofertas y los reclamos. No incluye datos de su mudanza.")
                    .font(.subheadline)
                    .environment(\.locale, Locale(identifier: "es_US"))
                Text("En una hoja de prueba, escriba una palabra en una línea y una X en una casilla. Guarde una copia y vuelva a abrirla en el lector que va a usar. Si falta algo, use papel. Guarde las hojas llenas en privado.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.locale, Locale(identifier: "es_US"))
                    .accessibilityIdentifier("move.paper-check-ES")
                link("ES", title: "Español · Guardar o imprimir")
                    .environment(\.locale, Locale(identifier: "es_US"))
            }
        } label: {
            Label("Seattle PDF · English / Español", systemImage: "printer")
                .frame(minHeight: 44)
                // On the label only. On the group it replaces the name of everything inside.
                .accessibilityIdentifier("move.paper-guide")
        }
    }

    @ViewBuilder private var phone: some View {
        if let blank = BlankGuide(.phone) {
            ShareLink(item: blank, preview: SharePreview("Moving day · Día de la mudanza")) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Save phone guide · English + Spanish")
                        Text("Guardar guía para el teléfono · bilingüe")
                            .environment(\.locale, Locale(identifier: "es_US"))
                    }
                } icon: {
                    Image(systemName: "square.and.arrow.up")
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
            }
            .accessibilityIdentifier("move.paper-phone")
        } else {
            Text("Phone guide unavailable · Guía no disponible")
                .foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    @ViewBuilder private func link(_ language: String, title: String) -> some View {
        let paper: BlankGuide.Paper = language == "ES" ? .spanish : .english
        if let blank = BlankGuide(paper) {
            ShareLink(item: blank, preview: SharePreview("\(paper.rawValue).pdf")) {
                Label(title, systemImage: "square.and.arrow.up")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("move.paper-" + language)
        } else {
            Text(language == "EN" ? "This copy is unavailable." : "Esta copia no está disponible.")
                .foregroundStyle(HomerTheme.secondaryInk)
        }
    }
}
