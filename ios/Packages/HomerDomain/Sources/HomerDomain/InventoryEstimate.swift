import Foundation
import HomerContracts

/// The numeric ranges stay attached to their original evidence. This is a
/// fixed vocabulary for reading them, including events written by older apps.
/// A free-form method from a photo must never become a label on a shared list.
public enum InventoryEstimate {
    static let scanWeight = "roomplan_category_estimate"
    static let legacyWeight = "inventory_weight_estimate"

    static func impliesMeasurement(_ method: String?) -> Bool {
        guard let method else { return false }
        switch method.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "measured", "roomplan_scan", "roomplan", "roomplan_measured", "scale", "scale_ticket", "weighed",
            "certified_weight", scanWeight, legacyWeight:
            return true
        default: return false
        }
    }

    /// Stale counts are checked by the caller. A placeholder, invalid
    /// range or invalid confidence must stay unknown in every unit.
    static func usable(_ raw: WeightRange) -> Bool {
        raw.method != "review_quantity" && raw.method != "unmeasured_group"
            && raw.highLb > 0 && raw.lowLb >= 0 && raw.lowLb <= raw.highLb
            && raw.highLb.isFinite && raw.confidence?.isFinite != false && (try? raw.validate()) != nil
    }
    static func usable(_ raw: VolumeRange) -> Bool {
        raw.method != "review_quantity" && raw.method != "unmeasured_group"
            && raw.highCuFt > 0 && raw.lowCuFt >= 0 && raw.lowCuFt <= raw.highCuFt
            && raw.highCuFt.isFinite && raw.confidence?.isFinite != false && (try? raw.validate()) != nil
    }

    /// Photo replies can describe their estimate. They cannot change the
    /// source of the item, declare household input or name a scale.
    static func photoMethod(_ method: String?) -> String? {
        if impliesMeasurement(method) { return "inventory_from_capture" }
        switch method {
        case "manual", "user_measured", "household_review", "prior_inventory", "inventory", "packed_size_v1":
            return "inventory_from_capture"
        case "walkthrough_step", "inventory_from_capture", "visual", "photo", "model_estimate",
            "inferred", "category_prior", "heuristic", "review_quantity", "unmeasured_group", nil:
            return method
        default: return "capture_method_unverified"
        }
    }

    /// Old scan candidates have source metadata. An item stream may not.
    /// Never infer that an unknown old item was scanned, manually weighed,
    /// or verified by a carrier. Validate the original before dropping a score.
    static func weight(_ value: WeightRange, origin: InventoryProposal.Candidate.Origin? = nil) -> WeightRange {
        guard usable(value) else { return value }
        if origin == .model {
            let method = photoMethod(value.method)
            return WeightRange(
                lowLb: value.lowLb, highLb: value.highLb,
                confidence: method == "inventory_from_capture" && value.method != method ? nil : value.confidence,
                method: method)
        }
        guard impliesMeasurement(value.method) else { return value }
        let method = origin == .measured || value.method == scanWeight ? scanWeight : legacyWeight
        return WeightRange(lowLb: value.lowLb, highLb: value.highLb, confidence: nil, method: method)
    }

    static func score(_ value: Double?, spanish: Bool = false) -> String {
        guard let value, (0...1).contains(value) else { return spanish ? "desconocida" : "unknown" }
        if value > 0, value < 0.0001 { return "<0.01%" }
        if value < 1, value > 0.9999 { return ">99.99%" }
        return ShipmentReading.number(value * 100) + "%"
    }

    /// Apple supplies a category level. The numeric score is a ranking convention
    /// used by Homer, never a measured probability or a fit tolerance.
    static func quality(_ value: Double?, spanish: Bool = false) -> String {
        guard let value, (0...1).contains(value) else { return spanish ? "desconocida" : "unknown" }
        if value >= 0.9 { return spanish ? "alta" : "high" }
        if value >= InventoryReviewPolicy.confirmAllConfidenceThreshold { return spanish ? "media" : "medium" }
        return spanish ? "baja" : "low"
    }

    static func recordedSize(_ range: VolumeRange) -> Bool {
        range.method == "measured" || range.method == "roomplan_scan"
    }

    static func inputLevel(_ value: Double?, includesSize: Bool) -> String {
        includesSize ? quality(value) : score(value)
    }

    /// A suggestion may have an arbitrary method string from the response.
    /// Render the context that actually supplied it. It cannot weigh a box.
    public enum PackingBasis: Sendable {
        case inventory, photo, suggestedWeight, supplies, time
        var title: String {
            switch self {
            case .inventory: "Inventory estimate"
            case .photo: "Visual estimate"
            case .suggestedWeight: "Packing plan estimate"
            case .supplies: "Materials estimate"
            case .time: "Time estimate"
            }
        }
    }
    public static func packingNote(_ basis: PackingBasis, method: String?, confidence: Double?) -> String {
        if basis == .inventory { return "\(basis.title) · Confidence \(quality(confidence))" }
        let claimed =
            photoMethod(method) == "inventory_from_capture"
            && method != "inventory_from_capture"
        return "\(basis.title) · Confidence \(score(claimed ? nil : confidence))"
    }

    public static func volumeNote(_ value: VolumeRange, spanish: Bool = false) -> String {
        guard usable(value) else { return spanish ? "volumen desconocido" : "volume unknown" }
        return note(value.method, confidence: value.confidence, weight: false, spanish: spanish)
    }
    public static func weightNote(_ value: WeightRange, spanish: Bool = false) -> String {
        guard usable(value) else { return spanish ? "peso desconocido" : "weight unknown" }
        let safe = weight(value)
        return note(safe.method, confidence: safe.confidence, weight: true, spanish: spanish)
    }

    /// Ranges can come from a gateway or an old household. Keep provenance
    /// copy finite and independent of arbitrary text supplied in the method.
    static func note(_ method: String?, confidence: Double?, weight: Bool, spanish es: Bool) -> String {
        let basis: String
        switch method {
        case scanWeight where weight:
            basis = es ? "estimación por tamaño y categoría" : "estimated from size and category"
        case legacyWeight where weight:
            basis = es ? "peso estimado del inventario" : "inventory weight estimate"
        case "walkthrough_step", "inventory_from_capture", "model_estimate", "photo", "visual":
            basis = es ? "estimación visual" : "visual estimate"
        case "measured", "roomplan_scan":
            basis = es ? "tamaño registrado" : "recorded size"
        case "packed_size_v1":
            basis = es ? "estimación por tamaño y cantidad" : "size and quantity estimate"
        case "heuristic", "category_prior":
            basis = es ? "según categoría" : "category estimate"
        case "household_review":
            basis = es ? "estimación del hogar" : "household estimate"
        case "manual", "user_measured":
            basis = es ? "marcado como manual" : "marked manual"
        case "prior_inventory":
            basis = es ? "inventario anterior" : "prior inventory"
        case "inferred":
            basis = es ? "estimación indirecta" : "inferred"
        case "inventory":
            basis = es ? "estimación del inventario" : "inventory estimate"
        default:
            basis = es ? "método sin verificar" : "method unverified"
        }
        let recorded = !weight && (method == "measured" || method == "roomplan_scan")
        let level = recorded ? quality(confidence, spanish: es) : score(confidence, spanish: es)
        if recorded {
            return basis + (es
                ? " · confianza " + level + " en el tipo de objeto"
                : " · " + level + " confidence in object type")
        }
        let label = basis + (es ? " · confianza " : " · confidence ") + level
        if method == scanWeight && weight {
            return label + (es ? " · categoría al escanear" : " · category at scan time")
        }
        return label
    }
}

extension ItemProjection {
    /// Keep source and unit attached even when a free-form label comes
    /// from an old or imported record.
    public var inventoryBasis: [String] {
        var notes: [String] = []
        if let size = currentVolume { notes.append("Size · " + InventoryEstimate.volumeNote(size)) }
        if let weight = currentWeight { notes.append("Weight · " + InventoryEstimate.weightNote(weight)) }
        return notes
    }
}
