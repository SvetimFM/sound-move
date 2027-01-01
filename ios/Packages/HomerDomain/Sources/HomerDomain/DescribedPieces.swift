import Foundation

/// A partial camera description can intentionally leave the original
/// group outside the carton's durable IDs. An exact name on the label is
/// a reason to check, never evidence of a link or a new remaining count.
struct DescribedPieces {
    let boxes: [UUID: [ItemProjection]]
    let possible: Set<UUID>

    init(items: [ItemProjection], boxes: [BoxProjection], assigned: [UUID: Int]) {
        let outside = items.filter { assigned[$0.id] == nil }
        guard !outside.isEmpty else {
            self.boxes = [:]
            possible = []
            return
        }
        let names = Dictionary(grouping: outside, by: { BoxPackingSession.identity($0.label) })
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var matches = [UUID: [ItemProjection]]()
        var hidden = Set<UUID>()
        for box in boxes {
            guard let summary = box.contentsSummary, !summary.isEmpty else { continue }
            let linked = box.itemIds.compactMap { byID[$0] }
            let known = linked.map(BoxPackingSession.itemText).joined(separator: ", ")
            var extra = summary
            if !linked.isEmpty && linked.count == box.itemIds.count {
                if known == summary
                    || CartonStyle.allCases.contains(where: {
                        Carton(id: box.id, roomId: box.roomId, style: $0, contents: linked).summary == summary
                    })
                {
                    continue
                }
                if summary.hasPrefix(known + ", ") { extra = String(summary.dropFirst(known.count + 2)) }
            }
            let fields = extra.components(separatedBy: CharacterSet(charactersIn: ",;·\n"))
            var seen = Set<UUID>()
            var found = [ItemProjection]()
            for field in [extra] + fields {
                let raw = field.trimmingCharacters(in: .whitespacesAndNewlines)
                let name = raw.replacingOccurrences(
                    of: #"(?i)^(?:\d{1,3}\s*[x×]\s*)|(?:\s+[x×]\s*\d{1,3})$"#, with: "", options: .regularExpression)
                let key = BoxPackingSession.identity(name)
                guard !key.isEmpty else { continue }
                for item in names[key] ?? [] where seen.insert(item.id).inserted {
                    found.append(item)
                    hidden.insert(item.id)
                }
            }
            if !found.isEmpty { matches[box.id] = found }
        }
        self.boxes = matches
        possible = hidden
    }
}
