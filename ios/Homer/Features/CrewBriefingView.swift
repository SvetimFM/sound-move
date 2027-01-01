import HomerData
import HomerDomain
import SwiftUI

/// The household can narrow the work privately. Only the frozen, checked
/// copy goes into the preview sheet and then a single system activity.
struct CrewBriefingView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.scenePhase) private var scene
    let moveId: UUID
    @State private var review: BriefingReview
    @State private var loading = true
    @State private var changed = false
    @State private var preview: BriefingReview.Preview?
    @State private var refresh = UUID()
    @State private var opened = false
    @State private var exceptions = false
    private struct Watch: Hashable {
        let household: UUID?
        let move: UUID
        let retry: UUID
    }

    init(moveId: UUID) {
        self.moveId = moveId
        _review = State(initialValue: .init(moveID: moveId))
    }
    private var es: Bool { review.choices.spanish }
    private var watch: Watch { .init(household: app.household?.id, move: moveId, retry: refresh) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                Picker("Language", selection: $review.choices.spanish) {
                    Text("English").tag(false)
                    Text("Español").tag(true)
                }.pickerStyle(.segmented).accessibilityIdentifier("briefing.language")
                if let list = review.source, review.moveID == moveId, review.owner == app.household?.id {
                    if list.available {
                        if changed {
                            Label(
                                es
                                    ? "La mudanza cambió. Revisa la selección de nuevo."
                                    : "The move changed. Review the selection again.",
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                            .foregroundStyle(HomerTheme.warning)
                        }
                        selection(list)
                    } else {
                        HomerSectionHeading(
                            title: es ? "Ya se terminó de cargar" : "Loading has ended",
                            detail: es
                                ? "Usa los registros de recogida y entrega para comprobar lo que viajó."
                                : "Use pickup and delivery records to check what went on the truck.")
                    }
                } else if loading {
                    ProgressView(es ? "Revisando la mudanza…" : "Checking the move…")
                } else {
                    Text(es ? "No se pudo abrir la mudanza actual." : "Couldn’t open the current move.")
                    Button(es ? "Volver a comprobar" : "Check again") { refresh = UUID() }.frame(minHeight: 44)
                }
            }
            .homerContent()
        }
        .homerScreen()
        .navigationTitle(es ? "Lista para la mudanza" : "Crew briefing")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: watch) {
            let request = watch
            loading = true
            preview = nil
            review = BriefingReview(moveID: request.move)
            do {
                for try await value in app.store.observeHelperBoard(id: request.move, household: request.household) {
                    guard !Task.isCancelled, request == watch else { return }
                    receive(value)
                }
            } catch {
                if !Task.isCancelled, request == watch { receive(nil) }
            }
        }
        .openSheet(item: $preview, onDismiss: { review.reset() }) { copy in
            BriefingPreview(
                preview: copy, authorize: { permit(copy) }, close: { if preview?.id == copy.id { preview = nil } })
        }
        .onChange(of: scene) { _, phase in
            if phase == .background {
                preview = nil
                review.reset()
                opened = false
                exceptions = false
            }
        }
    }

    @ViewBuilder private func selection(_ list: CrewList) -> some View {
        let choices = review.choices
        let hand = CrewHandout.count(list, choices: choices)
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HomerEyebrow(title: es ? "Solo para ti" : "Only you see this screen")
            HomerSectionHeading(
                title: hand.summary,
                detail: es
                    ? "Una tarea por caja. Los artículos de dentro no se vuelven a contar. Comprueba en persona qué se lleva cada quien."
                    : "Each box counts once, including what’s inside. Confirm in person who’s taking what.")
        }

        if !list.exceptions.isEmpty {
            DisclosureGroup(isExpanded: $exceptions) {
                Text(
                    es
                        ? "Estos registros quedan fuera de la copia. Revisa cada uno directamente."
                        : "These records stay off the copy. Check each one directly."
                )
                .font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                ForEach(Array(list.exceptions.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: row.localName)
                        Text(row.reason.reason(es)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine).padding(
                        .vertical, 6)
                }
            } label: {
                let count = list.exceptions.count
                Label(
                    es ? "Fuera de esta lista · \(count)" : "Left off this list · \(count)",
                    systemImage: "list.bullet.clipboard"
                )
                .frame(minHeight: 44)
            }.accessibilityIdentifier("briefing.holds")
        }
        if list.lines.isEmpty {
            Text(
                es
                    ? "No hay nada que compartir. Comprueba qué falta por cargar o añade los artículos que vas a llevar."
                    : "There’s nothing to hand over. Check the remaining work or add items you plan to move."
            )
            .foregroundStyle(HomerTheme.secondaryInk)
        } else {
            scope(list)
            options(list)
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                if hand.shareable {
                    Text(
                        es
                            ? "Verifica la copia antes de compartirla. Quien la reciba podrá guardarla o reenviarla."
                            : "Check the copy before sharing. Anyone who gets it can keep or forward it."
                    )
                    .font(.subheadline)
                    Button {
                        let latest = live()
                        preview = review.preview(check: latest, household: app.household?.id)
                        changed = preview == nil
                    } label: {
                        Text(es ? "Revisar la copia" : "Review handout")
                    }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("briefing.preview")
                } else {
                    Text(es ? "Elige al menos una tarea." : "Choose at least one task.").foregroundStyle(
                        HomerTheme.warning)
                }
                Button(es ? "Restablecer la selección" : "Reset choices") {
                    review.reset()
                    opened = false
                    changed = false
                }.frame(minHeight: 44).accessibilityIdentifier("briefing.reset")
            }
        }
    }

    private func scope(_ list: CrewList) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            HomerSectionHeading(title: es ? "Qué se lleva" : "What to carry")
            Picker(es ? "Habitación" : "Room", selection: $review.choices.roomID) {
                Text(es ? "Todas" : "All rooms").tag(UUID?.none)
                ForEach(list.areas) { area in
                    Text(verbatim: area.localName + " · " + area.marker.code).tag(Optional(area.id))
                }
            }.pickerStyle(.menu).frame(minHeight: 44).accessibilityIdentifier("briefing.room")
            let shown = list.lines.filter(review.choices.inScope)
            let count = shown.filter(review.choices.covers).count
            let waiting = shown.filter { $0.needsDecision && !review.choices.covers($0) }.count
            if waiting > 0 {
                Text(
                    es
                        ? "Sin confirmar · \(waiting). Elige lo que se va a cargar solo para esta copia."
                        : "Undecided · \(waiting). Choose what’s going for this copy only."
                )
                .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            Button {
                opened = true
            } label: {
                Label(
                    es ? "Elegir tareas · \(count) de \(shown.count)" : "Choose tasks · \(count) of \(shown.count)",
                    systemImage: "checklist"
                )
                .frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.bordered).accessibilityIdentifier("briefing.choose")
        }
        .openSheet(isPresented: $opened) {
            BriefingTasks(rows: list.lines.filter(review.choices.inScope), choices: $review.choices)
        }
    }

    private func options(_ list: CrewList) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            HomerSectionHeading(
                title: es ? "Solo para esta copia" : "Just for this copy",
                detail: es
                    ? "Las claves de habitación coinciden con las etiquetas. Las fotos, los precios y el contenido de cada caja se quedan fuera."
                    : "Room codes match the labels. Photos, prices and box contents stay private.")
            if list.lines.contains(where: \.canShowName) {
                Toggle(es ? "Nombres de las piezas sueltas" : "Loose item names", isOn: $review.choices.includeNames)
                    .frame(minHeight: 44).accessibilityIdentifier("briefing.names")
            }
            if list.areas.contains(where: { $0.marker.custom != nil }) {
                Toggle(es ? "Nombres de las habitaciones" : "Custom room names", isOn: $review.choices.includeRooms)
                    .frame(minHeight: 44).accessibilityIdentifier("briefing.rooms")
            }
            if list.lines.contains(where: \.canShowNote) {
                Toggle(es ? "Notas de desmontaje" : "Disassembly notes", isOn: $review.choices.includeNotes)
                    .frame(minHeight: 44).accessibilityIdentifier("briefing.notes")
            }
            if let destination = list.destination {
                Toggle(es ? "Dirección de destino" : "Destination address", isOn: $review.choices.includeDestination)
                    .frame(minHeight: 44).accessibilityIdentifier("briefing.destination")
                if review.choices.includeDestination { Text(verbatim: destination).font(.callout) }
            } else {
                Text(
                    es
                        ? "No hay una dirección de destino para incluir."
                        : "No destination street address is available to include."
                )
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            if review.choices.includeNames || review.choices.includeRooms || review.choices.includeNotes
                || review.choices.includeDestination
            {
                Text(
                    es
                        ? "Algunos datos se ocultan automáticamente. Comprueba que no haya nombres personales, códigos ni instrucciones privadas."
                        : "Homer hides some details automatically. Look for personal names, codes and private instructions before sharing."
                )
                .font(.footnote).foregroundStyle(HomerTheme.warning)
            }
        }
    }

    private func live() -> MoveBoard? {
        try? app.store.helperBoard(id: moveId, household: app.household?.id)
    }
    private func receive(_ value: MoveBoard?) {
        loading = false
        let change = review.observe(value, household: app.household?.id)
        if change != .same {
            preview = nil
            changed = change == .updated
            exceptions = false
            opened = false
        }
    }
    private func permit(_ copy: BriefingReview.Preview) -> Bool {
        guard scene == .active, preview?.id == copy.id,
            review.authorize(copy, check: live(), household: app.household?.id)
        else {
            changed = true
            preview = nil
            review.reset()
            return false
        }
        return true
    }
}

private struct BriefingTasks: View {
    let rows: [CrewList.Line]
    @Binding var choices: CrewChoices
    @Environment(\.dismiss) private var dismiss
    @State private var all = false
    private var es: Bool { choices.spanish }

    var body: some View {
        let count = rows.filter(choices.covers).count
        NavigationStack {
            List {
                Section {
                    Text(
                        es
                            ? "Elige solo lo que se va a cargar. Al incluir una caja, confirmas todo su contenido. Esta elección no modifica el inventario."
                            : "Choose only what’s going on the truck. Including a box confirms all its contents for this copy. Your saved inventory stays the same."
                    )
                    Text(es ? "\(count) de \(rows.count) seleccionadas" : "\(count) of \(rows.count) selected")
                        .font(.headline)
                }
                Section(es ? "Vista privada" : "Private review") {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { offset, row in
                        Toggle(isOn: Binding(get: { choices.covers(row) }, set: { choices.include(row, $0) })) {
                            VStack(alignment: .leading, spacing: 6) {
                                if let number = row.boxNumber {
                                    Text(es ? "Caja \(number)" : "Box \(number)").font(.headline)
                                } else {
                                    Text(
                                        verbatim: row.localName + " × " + (row.approximate ? "≈ " : "")
                                            + String(row.count)
                                    ).font(.headline)
                                }
                                if !row.localContents.isEmpty {
                                    Text(verbatim: row.localContents.joined(separator: " · ")).font(.subheadline)
                                }
                                Text(verbatim: row.marker.label(spanish: es)).font(.footnote)
                                if row.needsDecision {
                                    Text(
                                        choices.covers(row)
                                            ? (es ? "Confirmada solo aquí" : "Confirmed for this copy")
                                            : (es ? "Sin decidir" : "Undecided")
                                    )
                                    .font(.footnote).foregroundStyle(HomerTheme.warning)
                                }
                            }
                        }.frame(minHeight: 54).accessibilityIdentifier("briefing.row.\(offset)")
                    }
                }
                if rows.count > 1 {
                    Section {
                        if count < rows.count {
                            Button(
                                es
                                    ? "Incluir las \(rows.count) tareas de esta lista"
                                    : "Include all \(rows.count) tasks shown"
                            ) { all = true }
                            .frame(minHeight: 44).accessibilityIdentifier("briefing.all")
                        }
                        if count > 0 {
                            Button(es ? "Quitar todas las tareas de esta lista" : "Clear the tasks shown") {
                                for row in rows { choices.include(row, false) }
                            }.frame(minHeight: 44)
                        }
                    }
                }
            }.navigationTitle(es ? "Elegir tareas" : "Choose tasks")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(es ? "Listo" : "Done") { dismiss() }.accessibilityIdentifier("briefing.chosen")
                    }
                }
                .confirmationDialog(
                    es
                        ? "¿Confirmas todas las tareas que se muestran aquí?"
                        : "Have you checked every task shown here?", isPresented: $all, titleVisibility: .visible
                ) {
                    Button(es ? "Sí, incluirlas en esta copia" : "Yes, include them in this copy") {
                        var updated = choices
                        for row in rows { updated.include(row, true) }
                        choices = updated
                    }
                    Button(es ? "Cancelar" : "Cancel", role: .cancel) {}
                }
        }
    }
}

private struct BriefingPreview: View {
    let preview: BriefingReview.Preview
    let authorize: () -> Bool
    let close: () -> Void
    @State private var pdf: Data?
    @State private var failed = false
    @State private var pages = false
    @State private var share: HelperShare?
    private var hand: CrewHandout { preview.handout }
    private var es: Bool { hand.spanish }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                        HomerEyebrow(title: es ? "Vista previa" : "Handout preview")
                        HomerSectionHeading(title: hand.title, detail: hand.summary)
                            .accessibilityIdentifier("briefing.summary")
                        Text(verbatim: hand.scope)
                        Text(verbatim: hand.instruction)
                        if let whereTo = hand.destination { Text(verbatim: whereTo).font(.headline) }
                    }
                    ForEach(Array(hand.sections.enumerated()), id: \.offset) { _, section in
                        Text(verbatim: section.heading).font(.headline).accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
                        ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
                            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                                Text(verbatim: row.title).font(.body.weight(.medium))
                                ForEach(Array(row.details.enumerated()), id: \.offset) { _, detail in
                                    Text(verbatim: detail).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                                }
                                Divider()
                            }.accessibilityElement(children: .combine)
                        }
                    }
                    Text(verbatim: hand.note).font(.footnote)
                    actions
                }.homerContent()
            }.homerScreen()
                .navigationTitle(es ? "Revisar la copia" : "Review handout")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(es ? "Cerrar" : "Close", action: close).accessibilityIdentifier("briefing.close")
                    }
                    if pdf != nil {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                pages = true
                            } label: {
                                Label(es ? "Ver PDF" : "View PDF", systemImage: "doc.richtext")
                            }
                            .accessibilityIdentifier("briefing.inspect")
                        }
                    }
                }
                .task(id: preview.id) {
                    do {
                        let result = try await CrewHandoutPDF.prepare(hand)
                        if !Task.isCancelled { pdf = result }
                    } catch {
                        if !Task.isCancelled { failed = true }
                    }
                }
                .openSheet(item: $share, onDismiss: close) { activity in
                    HelperActivity(share: activity) {
                        if share?.id == activity.id { share = nil }
                    }
                }
                .openSheet(isPresented: $pages) {
                    if let pdf {
                        NavigationStack {
                            PDFKitPreview(data: pdf).navigationTitle(hand.title).navigationBarTitleDisplayMode(.inline)
                                .toolbar {
                                    ToolbarItem(placement: .confirmationAction) {
                                        Button(es ? "Listo" : "Done") { pages = false }.accessibilityIdentifier(
                                            "briefing.done")
                                    }
                                }
                        }
                    }
                }
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Divider()
            Text(
                es
                    ? "Al cerrar esta vista o compartir la copia, se borra tu selección. La copia que compartas no se actualizará."
                    : "Sharing or closing this preview resets your choices. A copy you send won’t update."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            if let pdf {
                Button {
                    guard share == nil, authorize() else { return }
                    share = HelperShare(payload: .pdf(pdf, name: es ? "Lista de mudanza.pdf" : "Crew briefing.pdf"))
                } label: {
                    Label(es ? "Imprimir o compartir PDF" : "Print or share PDF", systemImage: "doc.richtext")
                }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("briefing.pdf")
            } else if failed {
                Text(
                    es
                        ? "No se pudo generar el PDF. Aún puedes compartir el texto."
                        : "Couldn’t make the PDF. You can still share the text."
                )
                .font(.subheadline).foregroundStyle(HomerTheme.warning)
            } else {
                ProgressView(es ? "Preparando el PDF…" : "Preparing the PDF…")
            }
            Button {
                guard share == nil, authorize() else { return }
                share = HelperShare(payload: .text(hand.text))
            } label: {
                Label(es ? "Compartir como texto" : "Share as text", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.bordered).accessibilityIdentifier("briefing.text")
        }
    }
}
