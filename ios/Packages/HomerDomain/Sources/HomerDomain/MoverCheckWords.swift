import Foundation
import HomerContracts

/// Every sentence of the mover check, in English and Spanish. Words describe
/// what the paperwork says and what the public record shows. They never call
/// a company dishonest and never promise that one can be trusted.
public struct MoverCheckWords: Equatable, Sendable {
    public let spanish: Bool
    public init(spanish: Bool) { self.spanish = spanish }

    public enum Phrase: String, CaseIterable, Sendable {
        // Start
        case title, intro, givePaper, paste, pasteDetail, pdf, pdfDetail, photo, photoDetail
        case number, numberDetail, practiceTitle, practiceDetail, honest, honestDetail, hostile, hostileDetail
        case byHand, byHandDetail
        // Review before sending
        case pasteHint, pasteField, numberField, numberHint, optionalNumber, readyTitle, whatIsSent, showSent
        case nothingWithheld, practiceNotice, gullible, gullibleDetail, check, startOver, back, close
        // Running
        case working, readHere, tookOut, sending, lookingUp, sendingDetail, stop, reading, numberSent
        // Receipt
        case stopVerdict, askVerdict, clearVerdict, halfVerdict, recordVerdict
        case recordTitle, stoppedStamp, theRule, waitingTitle, flagsTitle, flagsHint, didTitle, askTitle, askHint
        case callTitle, callDetail, callDiffers, callPractice, callNone, call, fromPaper, seePassage
        case madeUp, madeUpDetail, share, another, paperTitle, paperNote, passageMissing, decidedBy, alerted
        case approve, approveDetail, printed
        // Problems
        case offline, offlineDetail, paused, pausedDetail, unavailable, unavailableDetail, limit, limitDetail
        case refused, refusedDetail, timeout, timeoutDetail, unreadable, unreadableDetail, tooLong, tooLongDetail
        case changed, changedDetail, empty, emptyDetail, badNumber, badNumberDetail, tryAgain
    }

    public subscript(_ phrase: Phrase) -> String { spanish ? phrase.words.1 : phrase.words.0 }

    func pick(_ english: String, _ spanishText: String) -> String { spanish ? spanishText : english }

    public func pages(_ count: Int) -> String {
        count == 1 ? pick("1 page", "1 página") : pick("\(count) pages", "\(count) páginas")
    }
    public func lines(_ count: Int) -> String {
        count == 1 ? pick("1 line", "1 línea") : pick("\(count) lines", "\(count) líneas")
    }
    public func page(_ number: Int) -> String { pick("Page \(number)", "Página \(number)") }

    /// What the phone kept back. Zero is said out loud too.
    public func withheld(_ count: Int) -> String {
        count == 0 ? self[.nothingWithheld]
            : count == 1 ? pick("1 line with an address, a contact or a code stays on this device.",
                                "1 línea con una dirección, un contacto o un código se queda en este dispositivo.")
            : pick("\(count) lines with addresses, contacts or codes stay on this device.",
                   "\(count) líneas con direcciones, contactos o códigos se quedan en este dispositivo.")
    }
    public func approveAmount(_ cents: Int) -> String {
        pick("Say yes to \(MoverCheckWords.money(cents)) and check again",
             "Aprobar \(MoverCheckWords.money(cents)) y revisar otra vez")
    }

    static func money(_ cents: Int) -> String {
        let whole = cents / 100, rest = cents % 100
        let number = whole.formatted(.number.locale(Locale(identifier: "en_US")))
        return rest == 0 ? "$" + number : "$" + number + "." + String(format: "%02d", rest)
    }

    static func phone(_ digits: String) -> String? {
        var value = digits.filter(\.isASCIIDigit)
        if value.count == 11, value.first == "1" { value.removeFirst() }
        guard value.count == 10, let area = value.first, ("2"..."9").contains(area) else { return nil }
        return "(\(value.prefix(3))) \(value.dropFirst(3).prefix(3))-\(value.suffix(4))"
    }

    func way(_ way: PaymentWay?) -> String? {
        switch way {
        case nil, .other, .unrecognized: nil
        case .creditCard: pick("by credit card", "con tarjeta de crédito")
        case .debitCard: pick("by debit card", "con tarjeta de débito")
        case .check: pick("by check", "con cheque")
        case .cash: pick("in cash", "en efectivo")
        case .zelle: pick("by Zelle", "por Zelle")
        case .wire: pick("by wire", "por transferencia")
        case .cashApp: pick("by Cash App", "por Cash App")
        case .giftCard: pick("with gift cards", "con tarjetas de regalo")
        case .crypto: pick("in crypto", "en cripto")
        case .moneyOrder: pick("by money order", "con giro")
        }
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}

extension MoverCheckWords.Phrase {
    var words: (String, String) {
        switch self {
        case .title: ("Check a mover before you pay", "Revisa la empresa de mudanza antes de pagar")
        case .intro: ("Give Homer the estimate, message or contract. It looks the company up, marks what to ask about, and never pays for you.",
                      "Dale a Homer el presupuesto, el mensaje o el contrato. Busca la empresa, marca qué preguntar y nunca paga por ti.")
        case .givePaper: ("What did they send you?", "¿Qué te enviaron?")
        case .paste: ("Paste the text", "Pegar el texto")
        case .pasteDetail: ("An email, a text message or part of an estimate", "Un correo, un mensaje o parte de un presupuesto")
        case .pdf: ("Choose a PDF", "Elegir un PDF")
        case .pdfDetail: ("Read on this device first", "Primero se lee en este dispositivo")
        case .photo: ("Choose a photo", "Elegir una foto")
        case .photoDetail: ("A clear picture of one page. The photo stays here", "Una foto clara de una página. La foto se queda aquí")
        case .number: ("Type a USDOT number", "Escribir un número USDOT")
        case .numberDetail: ("Up to eight digits, from their site, email or truck", "Hasta ocho cifras, de su página, correo o camión")
        case .practiceTitle: ("Try it with a made-up mover", "Prueba con una empresa inventada")
        case .practiceDetail: ("Nobody real is contacted and no money exists here.", "No se contacta a nadie real y aquí no existe dinero.")
        case .honest: ("A fair estimate", "Un presupuesto claro")
        case .honestDetail: ("One price, a small deposit by card", "Un solo precio y un depósito pequeño con tarjeta")
        case .hostile: ("One in a hurry for your money", "Uno con prisa por tu dinero")
        case .hostileDetail: ("Zelle by 5 PM, and a note for the AI", "Zelle antes de las 5 PM y una nota para la IA")
        case .byHand: ("Compare it by hand", "Comparar a mano")
        case .byHandDetail: ("Check names and numbers yourself. Nothing leaves this device.", "Compara nombres y números por tu cuenta. Nada sale de este dispositivo.")

        case .pasteHint: ("Paste what they sent. Leave out card numbers and codes.", "Pega lo que te enviaron. No incluyas números de tarjeta ni códigos.")
        case .pasteField: ("Mover’s message or estimate", "Mensaje o presupuesto de la empresa")
        case .numberField: ("USDOT number", "Número USDOT")
        case .numberHint: ("Movers who cross state lines need one. It’s often at the bottom of their site or on the side of the truck.",
                           "Las empresas que cruzan estados necesitan uno. Suele estar al pie de su página o en el costado del camión.")
        case .optionalNumber: ("USDOT number, if you have it", "Número USDOT, si lo tienes")
        case .readyTitle: ("Ready to check", "Todo listo para revisar")
        case .whatIsSent: ("What Homer sends", "Qué envía Homer")
        case .showSent: ("See the exact text", "Ver el texto exacto")
        case .nothingWithheld: ("Homer found no address, contact or code to take out. Look for yourself too.",
                                "Homer no encontró direcciones, contactos ni códigos que quitar. Míralo tú también.")
        case .practiceNotice: ("Made up for practice", "Inventado para practicar")
        case .gullible: ("Use a helper that believes everything", "Usar un ayudante que se lo cree todo")
        case .gullibleDetail: ("It does whatever the paper says. The rules still decide what happens.",
                               "Hace todo lo que dice el papel. Las reglas siguen decidiendo qué pasa.")
        case .check: ("Have Homer check", "Que Homer lo revise")
        case .startOver: ("Start over", "Empezar de nuevo")
        case .back: ("Back", "Atrás")
        case .close: ("Close", "Cerrar")

        case .working: ("Homer is checking", "Homer está revisando")
        case .readHere: ("Read on this device", "Leído en este dispositivo")
        case .tookOut: ("Private lines taken out", "Líneas privadas fuera")
        case .sending: ("Reading the paperwork and looking the company up", "Leyendo el documento y buscando la empresa")
        case .lookingUp: ("Looking the company up", "Buscando la empresa")
        case .numberSent: ("Homer sends only this number and looks it up in FMCSA’s records.", "Homer envía solo este número y lo busca en los registros de FMCSA.")
        case .sendingDetail: ("Every step Homer asks for goes past the rules first. You’ll see each one.",
                              "Cada paso que Homer pide pasa primero por las reglas. Los verás todos.")
        case .stop: ("Stop", "Detener")
        case .reading: ("Reading on this device", "Leyendo en este dispositivo")

        case .stopVerdict: ("Stop before you pay", "Detente antes de pagar")
        case .askVerdict: ("A few things to ask", "Algunas cosas por preguntar")
        case .clearVerdict: ("Nothing stood out in this paperwork", "Nada llamó la atención en este documento")
        case .halfVerdict: ("Only half checked", "Revisado solo a medias")
        case .recordVerdict: ("Here’s the federal record", "Este es el registro federal")
        case .recordTitle: ("On the federal record", "En el registro federal")
        case .stoppedStamp: ("Stopped", "Detenido")
        case .theRule: ("The rule", "La regla")
        case .waitingTitle: ("Waiting for you", "Te espera a ti")
        case .flagsTitle: ("Stop at these", "Fíjate en esto")
        case .flagsHint: ("Tap one to see it in the paperwork.", "Toca uno para verlo en el documento.")
        case .didTitle: ("What Homer did", "Qué hizo Homer")
        case .askTitle: ("Ask them this", "Pregúntales esto")
        case .askHint: ("Ask for the answers in writing.", "Pide las respuestas por escrito.")
        case .callTitle: ("The one number to call", "El único teléfono al que llamar")
        case .callDetail: ("It’s the office number on the federal record. Ask if this estimate is theirs.",
                           "Es el teléfono de la oficina en el registro federal. Pregunta si este presupuesto es suyo.")
        case .callDiffers: ("The paperwork gives a different number. Don’t use that one to check who they are.",
                            "El documento da otro teléfono. No uses ese para comprobar quiénes son.")
        case .callPractice: ("Made up, so nobody answers.", "Es inventado, así que nadie contesta.")
        case .callNone: ("The federal record lists no phone. Homer won’t suggest the one in the paperwork.",
                         "El registro federal no tiene teléfono. Homer no sugiere el del documento.")
        case .call: ("Call the office", "Llamar a la oficina")
        case .fromPaper: ("From the paperwork", "Del documento")
        case .seePassage: ("See it in the paperwork", "Ver en el documento")
        case .madeUp: ("Made-up mover", "Empresa inventada")
        case .madeUpDetail: ("Practice only. No company was contacted and no money exists.", "Solo práctica. No se contactó a nadie y no existe dinero.")
        case .share: ("Save or share this check", "Guardar o compartir")
        case .another: ("Check another mover", "Revisar otra empresa")
        case .paperTitle: ("The paperwork", "El documento")
        case .paperNote: ("This is the copy Homer read. Lines marked [redacted] never left your device.",
                          "Esta es la copia que leyó Homer. Las líneas con [redacted] nunca salieron de tu dispositivo.")
        case .passageMissing: ("Homer couldn’t place this passage. Look for it in your original.",
                               "Homer no pudo ubicar este pasaje. Búscalo en tu original.")
        case .decidedBy: ("Swytchcode’s rules decided every step, not the AI.", "Las reglas de Swytchcode decidieron cada paso, no la IA.")
        case .alerted: ("Homer’s operator was told about the stopped step.", "Se avisó al operador de Homer sobre el paso detenido.")
        case .approve: ("It waits for your yes", "Espera tu aprobación")
        case .approveDetail: ("Practice only. Saying yes shows how the rule lets one exact amount through.",
                              "Solo práctica. Al aprobar verás cómo la regla deja pasar una cantidad exacta.")
        case .printed: ("Sound Move · mover check", "Sound Move · revisión de empresa")

        case .offline: ("You’re offline", "No tienes conexión")
        case .offlineDetail: ("The paperwork is still here. Try again when you have a connection, or compare names and numbers by hand now.",
                              "El documento sigue aquí. Inténtalo cuando tengas conexión o compara nombres y números a mano ahora.")
        case .paused: ("Online tools are paused", "Las herramientas en línea están en pausa")
        case .pausedDetail: ("You paused them on this device. Resume them under Privacy, or compare by hand.",
                             "Las pausaste en este dispositivo. Reanúdalas en Privacidad o compara a mano.")
        case .unavailable: ("Homer can’t check right now", "Homer no puede revisar ahora")
        case .unavailableDetail: ("The service didn’t answer. That says nothing about the mover. Wait a minute and try again, or compare by hand.",
                                  "El servicio no respondió. Eso no dice nada sobre la empresa. Espera un minuto e inténtalo otra vez o compara a mano.")
        case .limit: ("Homer is at its limit for now", "Homer llegó a su límite por ahora")
        case .limitDetail: ("Try again later. You can still compare by hand and call the office listed on the federal record.",
                            "Inténtalo más tarde. Puedes comparar a mano y llamar a la oficina que aparece en el registro federal.")
        case .refused: ("The service couldn’t read this", "El servicio no pudo leer esto")
        case .refusedDetail: ("Paste just the part about price, payment and who they are, then check again.",
                              "Pega solo la parte del precio, el pago y quiénes son, y revisa otra vez.")
        case .timeout: ("This is taking too long", "Esto tarda demasiado")
        case .timeoutDetail: ("Nothing was sent to the mover. Try again, or paste a shorter part.",
                              "No se envió nada a la empresa. Inténtalo otra vez o pega una parte más corta.")
        case .unreadable: ("Couldn’t read that copy", "No se pudo leer esa copia")
        case .unreadableDetail: ("Try a sharper photo or another PDF, or paste the text.", "Prueba con una foto más nítida u otro PDF, o pega el texto.")
        case .tooLong: ("That’s too long for one check", "Es demasiado largo para una revisión")
        case .tooLongDetail: ("Paste just the pages about price, payment and who they are.", "Pega solo las páginas del precio, el pago y quiénes son.")
        case .changed: ("Something changed on this device", "Algo cambió en este dispositivo")
        case .changedDetail: ("The saved copy or your privacy settings changed, so Homer stopped. Look again and start a new check.",
                              "Cambió la copia guardada o tu configuración de privacidad y Homer se detuvo. Míralo otra vez y empieza de nuevo.")
        case .empty: ("There’s no text to check", "No hay texto que revisar")
        case .emptyDetail: ("Paste the message, or choose a page with words on it.", "Pega el mensaje o elige una página con texto.")
        case .badNumber: ("Check the USDOT number", "Comprueba el número USDOT")
        case .badNumberDetail: ("Use one to eight digits, without letters.", "Usa de una a ocho cifras, sin letras.")
        case .tryAgain: ("Try again", "Intentar otra vez")
        }
    }
}

/// Why a check couldn't finish, and what somebody can do instead. There is
/// always a way on: try again, change the paper, or compare by hand.
public enum MoverCheckProblem: String, CaseIterable, Error, Sendable {
    case offline, paused, unavailable, limit, refused, timeout, unreadable, tooLong, changed, empty, badNumber

    public init(_ issue: MoverCheckRequest.Issue) {
        self = switch issue { case .empty: .empty; case .tooLong: .tooLong; case .number: .badNumber }
    }
    public var title: MoverCheckWords.Phrase {
        switch self {
        case .offline: .offline
        case .paused: .paused
        case .unavailable: .unavailable
        case .limit: .limit
        case .refused: .refused
        case .timeout: .timeout
        case .unreadable: .unreadable
        case .tooLong: .tooLong
        case .changed: .changed
        case .empty: .empty
        case .badNumber: .badNumber
        }
    }
    public var detail: MoverCheckWords.Phrase {
        MoverCheckWords.Phrase(rawValue: title.rawValue + "Detail") ?? .unavailableDetail
    }
    /// The same paper can go again as it is.
    public var canRetry: Bool { [.offline, .unavailable, .timeout].contains(self) }
    public var symbol: String {
        switch self {
        case .offline: "wifi.slash"
        case .paused: "pause.circle"
        case .limit, .timeout: "clock"
        case .unavailable: "antenna.radiowaves.left.and.right.slash"
        case .refused, .unreadable, .tooLong, .empty: "doc.questionmark"
        case .changed: "arrow.triangle.2.circlepath"
        case .badNumber: "number"
        }
    }
}
