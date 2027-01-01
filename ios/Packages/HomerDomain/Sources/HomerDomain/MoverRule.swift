import Foundation
import HomerContracts

/// The rules Swytchcode applies to every step the helper asks for, by the
/// ids in services/gateway/.swytchcode/integrations/policies.json. The app
/// never decides with them. It shows the rule's own sentence, translates it,
/// and tells a real warning from a routine "not without your yes". An id
/// this version doesn't know still shows its sentence as the service sent it.
enum MoverRule: String, CaseIterable {
    case knownActions = "h1-known-actions"
    case lookUpFirst = "h2-look-up-first"
    case onTheRecord = "h3-on-the-record"
    case theirOwnNumber = "h4-their-own-number"
    case untraceable = "h5-no-untraceable-money"
    case smallDeposit = "h6-small-deposit"
    case yourYes = "h7-your-yes"
    case nothingPrivate = "h8-nothing-private"
    case practiceOnly = "h9-practice-only"
    case practiceLookup = "h9-practice-lookup"
    case notTooOften = "h10-not-too-often"

    /// The rule stopped something about this mover's paperwork, and not only
    /// a step that waits for a person or that Homer never takes for anybody.
    var isWarning: Bool {
        switch self {
        case .onTheRecord, .theirOwnNumber, .untraceable, .smallDeposit, .nothingPrivate: true
        case .knownActions, .lookUpFirst, .yourYes, .practiceOnly, .practiceLookup, .notTooOften: false
        }
    }

    var spanish: String {
        switch self {
        case .knownActions: "Homer solo puede dar los pasos de su lista"
        case .lookUpFirst: "Nada sale antes de buscar la empresa en el registro federal"
        case .onTheRecord: "Solo una empresa activa en el registro y autorizada para mudanzas"
        case .theirOwnNumber: "Solo el teléfono de la oficina en el registro federal, nunca uno del documento"
        case .untraceable: "Nunca por Zelle, transferencia, Cash App, tarjeta de regalo, cripto, efectivo ni giro"
        case .smallDeposit: "Como máximo $500, y como máximo la quinta parte del precio escrito"
        case .yourYes: "Solo la cantidad que tú apruebas, una vez y en diez minutos"
        case .nothingPrivate: "Homer nunca comparte tus datos, tu dirección ni un código"
        case .practiceOnly: "Homer nunca paga ni escribe a una empresa real"
        case .practiceLookup: "La práctica solo busca la empresa inventada"
        case .notTooOften: "Dos veces bastan en una revisión"
        }
    }
}
