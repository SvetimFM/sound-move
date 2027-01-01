import Foundation
import HomerContracts

/// The only value used to render an export. A choice can add reviewed
/// names, notes or a formatted destination. Private source rows stay behind.
public struct CrewHandout: Sendable, Equatable {
    public struct Section: Equatable, Sendable {
        public let heading: String
        public let rows: [Row]
    }
    public struct Row: Equatable, Sendable {
        public let title: String
        public let details: [String]
    }
    public let spanish: Bool
    public let title: String
    public let summary: String
    public let instruction: String
    public let destination: String?
    public let scope: String
    public let sections: [Section]
    public let note: String
    public let shareable: Bool
    public let tasks: Int
    public let partial: Bool
    public var text: String {
        var all = [title, summary, scope, instruction]
        if let destination { all.append(destination) }
        for section in sections {
            all.append("")
            all.append(section.heading)
            for row in section.rows {
                all.append(row.title)
                all += row.details.map { "   " + $0 }
            }
        }
        return (all + ["", note]).joined(separator: "\n")
    }

    private static func cartons(_ n: Int, _ es: Bool) -> String {
        "\(n) " + (es ? (n == 1 ? "caja" : "cajas") : (n == 1 ? "box" : "boxes"))
    }

    public struct Count: Sendable {
        public let tasks: Int
        public let summary: String
        public var shareable: Bool { tasks > 0 }
    }

    /// A change to one checkbox should not reformat hundreds of ranges.
    public static func count(_ list: CrewList, choices: CrewChoices) -> Count {
        count(list.lines.lazy.filter(choices.covers), spanish: choices.spanish)
    }

    private static func count(_ rows: some Sequence<CrewList.Line>, spanish es: Bool) -> Count {
        var pieces = 0
        var cartonCount = 0
        var tasks = 0
        var approximate = false
        for line in rows {
            tasks += 1
            if line.boxNumber != nil {
                cartonCount += 1
            } else {
                pieces += line.count
                approximate = approximate || line.approximate
            }
        }
        let descriptor =
            es ? (pieces == 1 ? "pieza suelta" : "piezas sueltas") : (pieces == 1 ? "loose piece" : "loose pieces")
        let about = approximate ? (es ? "Aprox. " : "About ") : ""
        return Count(tasks: tasks, summary: "\(about)\(pieces) \(descriptor) · \(cartons(cartonCount,es))")
    }

    init(_ list: CrewList, _ choices: CrewChoices) {
        let es = choices.spanish
        spanish = es
        title = es ? "Lista para la mudanza" : "Crew briefing"
        let selected = list.lines.filter(choices.covers)
        tasks = selected.count
        shareable = list.available && !selected.isEmpty
        partial = selected.count != list.lines.count || !list.exceptions.isEmpty
        let loose = selected.filter { $0.boxNumber == nil }
        let boxes = selected.filter { $0.boxNumber != nil }
        summary = Self.count(selected, spanish: es).summary
        // Keep the suggested loose order even when it interleaves rooms.
        // A subtotal appears once per room, on its first loose line.
        var roomTotals = Dictionary(grouping: selected, by: { $0.marker.id })
        scope =
            partial
            ? (es
                ? "Lista parcial. Confirma con la familia qué falta y qué se queda antes de cargar."
                : "Partial list. Ask the household what’s missing and what stays behind before loading.")
            : (es
                ? "Confirma con la familia qué se lleva y qué se queda antes de cargar."
                : "Check with the household what goes and what stays before loading.")
        instruction =
            es
            ? "Orden sugerido. Usa las claves de habitación para identificar los grupos. Confirma la ubicación al llegar."
            : "Suggested order. Match room codes to identify groups. Ask where to put them on arrival."
        note =
            es
            ? "Solo para planificar. Verifica el peso y cómo manipular cada bulto. No acredita recogida, entrega, precios ni acuerdos."
            : "For planning only. Check weights and handling in person. This list records no pickup, delivery, price or agreement."
        destination =
            choices.includeDestination && list.available
            ? list.destination.map { (es ? "Destino · " : "Destination · ") + $0 } : nil

        var result: [Section] = []
        var ordinal = 0
        func place(_ line: CrewList.Line) -> String {
            line.marker.label(spanish: es, names: choices.includeRooms)
        }
        func flags(_ line: CrewList.Line) -> String {
            var flags = [String]()
            if line.fragile { flags.append(es ? "Frágil" : "Fragile") }
            if let high = line.item?.currentWeight?.highLb, high >= CrewBriefing.heavyWeightThresholdLb {
                flags.append(es ? "Puede pesar mucho" : "May be heavy")
            }
            return flags.map { " · " + $0 }.joined()
        }
        var rows: [Row] = []
        for line in loose {
            guard let item = line.item else { continue }
            ordinal += 1
            let fallback = CrewText.category(item.category, es)
            let name = choices.includeNames ? (line.safeName ?? fallback) : fallback
            let qty = line.approximate ? (es ? "aprox. " : "about ") : ""
            let main = "\(ordinal). \(name) × \(qty)\(line.count)" + flags(line)
            var details = [place(line)]
            if let same = roomTotals.removeValue(forKey: line.marker.id),
                same.count > 1, same.count < selected.count
            {
                let total = Self.count(same, spanish: es)
                details.append((es ? "Total de esta habitación · " : "Room subtotal · ") + total.summary)
            }
            details += Self.estimates(item, es)
            if choices.includeNotes, let note = item.disassemblyNotes, !note.isEmpty {
                let hidden = es ? "[OCULTO]" : "[REDACTED]"
                details.append((es ? "Nota · " : "Note · ") + (line.safeNote ?? hidden))
            }
            rows.append(.init(title: main, details: details))
        }
        if !rows.isEmpty {
            let heading = es ? "Piezas sueltas · estimaciones por grupo" : "Loose pieces · estimates per group"
            result.append(.init(heading: heading, rows: rows))
        }
        let groups = Dictionary(grouping: boxes, by: { $0.marker.id })
        for area in list.areas {
            guard let group = groups[area.id], let first = group.first else { continue }
            let heading = place(first) + " · " + Self.cartons(group.count, es)
            let rows = group.compactMap { box -> Row? in
                guard let number = box.boxNumber else { return nil }
                ordinal += 1
                let label = es ? "Caja" : "Box"
                return .init(title: "\(ordinal). \(label) \(number)" + flags(box), details: [])
            }
            result.append(.init(heading: heading, rows: rows))
        }
        sections = result
    }

    private static func estimates(_ item: ItemProjection, _ es: Bool) -> [String] {
        func estimate(_ low: Double, _ high: Double, _ unit: String, _ note: String) -> String? {
            guard high <= 1_000_000 else { return nil }
            return "\(InventoryPrecision.range(low, high)) \(unit) · \(note)"
        }
        let weight = item.currentWeight.flatMap {
            estimate($0.lowLb, $0.highLb, "lb", InventoryEstimate.weightNote($0, spanish: es))
        }
        let volume = item.currentVolume.flatMap {
            estimate($0.lowCuFt, $0.highCuFt, "ft³", InventoryEstimate.volumeNote($0, spanish: es))
        }
        return [
            weight ?? (es ? "Peso desconocido" : "Weight unknown"),
            volume ?? (es ? "Volumen desconocido" : "Volume unknown"),
        ]
    }
}
