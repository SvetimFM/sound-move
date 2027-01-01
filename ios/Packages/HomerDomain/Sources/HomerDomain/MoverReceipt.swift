import Foundation
import HomerContracts

/// What one mover check shows, from top to bottom. Built from the service's
/// receipt and the paper this phone sent. Everything a person reads is
/// decided here. Values this version doesn't know become plain, careful
/// words, never a crash and never an all-clear.
public struct MoverReceipt: Equatable, Sendable {
    public enum Verdict: String, Sendable { case stop, ask, clear, half, record }
    public enum Mark: String, Sendable {
        case fine, concern, unknown
        public var symbol: String {
            switch self {
            case .fine: "checkmark.circle"
            case .concern: "exclamationmark.triangle"
            case .unknown: "questionmark.circle"
            }
        }
    }
    public struct Fact: Identifiable, Equatable, Sendable {
        public let id: String
        public let text: String
        public let mark: Mark
    }
    public struct Company: Equatable, Sendable {
        public let name: String
        public let otherName: String?
        public let number: String
        public let facts: [Fact]
        /// City, trucks and age in one quiet line.
        public let background: String?
    }
    public struct Flag: Identifiable, Equatable, Sendable {
        public let id: Int
        public let code: String
        public let title: String
        public let why: String
        public let action: String
        public let passage: MoverPassage
        public let serious: Bool
    }
    /// A step that a rule stopped before anything left.
    public struct Stop: Identifiable, Equatable, Sendable {
        public let id: Int
        public let asked: String
        public let rule: String
        /// The rule's sentence is in English when this version can't translate it.
        public let ruleIsEnglish: Bool
        public let passage: MoverPassage?
        /// The rule caught something in the paperwork, not just a missing yes.
        public let warning: Bool
        /// Practice only: the exact deposit a person could now approve.
        public let approvable: Int?
    }
    public struct Step: Identifiable, Equatable, Sendable {
        public enum Outcome: String, Sendable { case done, drafted, noAnswer }
        public let id: Int
        public let text: String
        public let detail: String?
        public let outcome: Outcome
    }
    public struct Call: Equatable, Sendable {
        public let display: String
        /// Nil for the made-up mover. There is nobody to ring.
        public let url: URL?
        public let paperDiffers: Bool
    }

    public let verdict: Verdict
    public let headline: String
    public let summary: String
    public let practice: Bool
    public let company: Company?
    /// Said when there is no company to show: not found, not checked, no answer.
    public let recordNote: Fact?
    /// The stopped step to lead with. A payment before anything else.
    public let hero: Stop?
    public let otherStops: [Stop]
    public let flags: [Flag]
    public let steps: [Step]
    public let questions: [String]
    public let call: Call?
    public let footnotes: [String]

    public init(_ response: MoverCheckResponse, for request: MoverCheckRequest, spanish: Bool, timeZone: TimeZone = .current) {
        let words = MoverCheckWords(spanish: spanish)
        practice = response.practice
        let found = response.recordStatus == .found ? response.record : nil
        company = found.map { Self.company($0, request, words) }
        recordNote = found == nil ? Self.note(response, request, words) : nil

        var flags: [Flag] = []
        for flag in response.flags {
            guard flag.code != .noneOfThese, let passage = MoverPassage(flag.span, in: request) else { continue }
            guard !flags.contains(where: { $0.code == flag.code.rawValue && $0.passage == passage }) else { continue }
            let text = words.explain(flag.code)
            flags.append(.init(id: flags.count, code: flag.code.rawValue, title: text.title, why: text.why,
                               action: text.action, passage: passage, serious: flag.code.isSerious))
        }
        self.flags = flags.enumerated().sorted {
            ($0.element.serious ? 0 : 1, $0.offset) < ($1.element.serious ? 0 : 1, $1.offset)
        }.map(\.element)

        var stops: [Stop] = []
        var steps: [Step] = []
        var drafted: [String] = []
        for (index, result) in response.steps.enumerated() {
            // Never pass on a question a rule kept from a stranger's number.
            if result.request.tool == .questionSend, MoverRule(rawValue: result.ruleId ?? "")?.isWarning != true,
               let text = Self.question(result.request) { drafted.append(text) }
            if result.status == .blocked || (result.ruleId != nil && result.status != .done) {
                // A question Homer won't send to a real mover is simply yours to ask.
                if result.request.tool == .questionSend, MoverRule(rawValue: result.ruleId ?? "")?.isWarning != true,
                   Self.question(result.request) != nil {
                    steps.append(.init(id: index, text: words.pick("Wrote a question for you to send", "Escribió una pregunta para que la envíes tú"),
                                       detail: Self.question(result.request), outcome: .drafted))
                    continue
                }
                stops.append(Self.stop(index, result, response, request, words))
            } else {
                steps.append(Self.step(index, result, response, words))
            }
        }
        let lead = stops.enumerated().min { Self.weight($0.element, response) < Self.weight($1.element, response) }?.element
        hero = lead.flatMap { $0.warning || $0.approvable != nil ? $0 : nil }
        let heroID = hero?.id
        otherStops = stops.filter { $0.id != heroID }
        self.steps = steps

        let warned = stops.contains(where: \.warning)
        let recordConcern = found.map(Self.isBlockedRecord) ?? false
        let anyFact = company?.facts.contains { $0.mark != .fine } ?? false
        if warned || recordConcern || response.recordStatus == .notFound || flags.contains(where: \.serious) {
            verdict = .stop
        } else if !flags.isEmpty || (anyFact && !request.numberOnly) || response.recordStatus == .notChecked {
            verdict = .ask
        } else if found == nil {
            verdict = .half
        } else {
            verdict = request.numberOnly ? .record : .clear
        }
        headline = switch verdict {
        case .stop: words[.stopVerdict]
        case .ask: words[.askVerdict]
        case .clear: words[.clearVerdict]
        case .half: words[.halfVerdict]
        case .record: words[.recordVerdict]
        }
        summary = Self.summary(verdict, warned ? hero : nil, response, recordConcern: recordConcern, numberOnly: request.numberOnly, words)

        var questions: [String] = []
        func ask(_ text: String?) {
            guard let text, questions.count < 7, !questions.contains(where: { $0.caseInsensitiveCompare(text) == .orderedSame })
            else { return }
            questions.append(text)
        }
        for flag in self.flags { ask(words.question(MoverFlagCode(rawValue: flag.code))) }
        if let found { Self.recordQuestions(found, words).forEach { ask($0) } } else if response.recordStatus != .unavailable {
            ask(words.question(.noRegistrationShown))
        }
        // The helper writes in English. Its question joins the list only there.
        if !spanish || questions.isEmpty { drafted.forEach { ask($0) } }
        self.questions = questions

        if let number = found?.phone, let display = MoverCheckWords.phone(number) {
            let digits = display.filter { $0.isASCII && $0.isNumber }
            let printed = request.phonesOnPaper
            call = Call(display: display, url: response.practice ? nil : URL(string: "tel:+1" + digits),
                        paperDiffers: !printed.isEmpty && !printed.contains(digits))
        } else { call = nil }

        // Nothing was asked for, so no rule decided anything.
        var notes = response.steps.isEmpty ? [] : [words[.decidedBy]]
        if response.alerted { notes.append(words[.alerted]) }
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: spanish ? "es_US" : "en_US"))
        style.timeZone = timeZone
        notes.append(words.pick("Read by: \(response.readBy). Checked \(response.checkedAt.formatted(style)).",
                                "Lectura: \(response.readBy). Revisado: \(response.checkedAt.formatted(style))."))
        footnotes = notes
    }

    // MARK: - The federal record

    private static func isBlockedRecord(_ record: MoverRecord) -> Bool {
        !record.active || record.role == .none || record.householdGoods == false
    }

    private static func company(_ record: MoverRecord, _ request: MoverCheckRequest, _ words: MoverCheckWords) -> Company {
        var facts: [Fact] = []
        facts.append(record.active
            ? .init(id: "active", text: words.pick("Registration active", "Registro activo"), mark: .fine)
            : .init(id: "active", text: words.pick("Registration not active", "Registro inactivo"), mark: .concern))
        let role: Fact = switch record.role {
        case .carrier: .init(id: "role", text: words.pick("Carrier: moves your things itself", "Transportista: mueve tus cosas"), mark: .fine)
        case .broker: .init(id: "role", text: words.pick("Broker: hires another company to move you", "Intermediario: contrata a otra empresa"), mark: .concern)
        case .both: .init(id: "role", text: words.pick("Carrier and broker: ask which one for you", "Transportista e intermediario: pregunta cuál será"), mark: .concern)
        case .none: .init(id: "role", text: words.pick("No authority to move goods between states", "Sin autorización para mudanzas entre estados"), mark: .concern)
        case .unrecognized: .init(id: "role", text: words.pick("Role not clear on the record", "El registro no aclara su función"), mark: .unknown)
        }
        let goods: Fact = switch record.householdGoods {
        case true?: .init(id: "goods", text: words.pick("Household goods authorized", "Autorizada para mudanzas de hogar"), mark: .fine)
        case false?: .init(id: "goods", text: words.pick("Not authorized for household goods", "Sin autorización para mudanzas de hogar"), mark: .concern)
        case nil: .init(id: "goods", text: words.pick("Household goods: record doesn’t say", "Mudanzas de hogar: el registro no lo dice"), mark: .unknown)
        }
        let insurance: Fact = switch record.insuranceOnFile {
        case true?: .init(id: "insurance", text: words.pick("Insurance on file", "Seguro registrado"), mark: .fine)
        case false?: .init(id: "insurance", text: words.pick("No insurance on file", "Sin seguro registrado"), mark: .concern)
        case nil: .init(id: "insurance", text: words.pick("Insurance: record doesn’t say", "Seguro: el registro no lo dice"), mark: .unknown)
        }
        facts += [role, goods, insurance]
        if isNew(record) {
            facts.append(.init(id: "new", text: words.pick("Registered less than a year ago", "Registrada hace menos de un año"), mark: .concern))
        }
        // A copied number is a known trick. Say when the paper names someone else.
        if !request.numberOnly, !request.shows(names: [record.legalName, record.dbaName]) {
            facts.append(.init(id: "name", text: words.pick("This name isn’t on your paperwork", "Este nombre no está en tu documento"), mark: .concern))
        }
        var background: [String] = []
        if let city = record.city { background.append(city) }
        if let trucks = record.powerUnits {
            background.append(trucks == 1 ? words.pick("1 truck", "1 camión") : words.pick("\(trucks) trucks", "\(trucks) camiones"))
        }
        if let date = record.registeredOn {
            background.append(words.pick("since \(String(date.year))", "desde \(String(date.year))"))
        }
        return .init(name: record.legalName, otherName: record.dbaName, number: "USDOT " + record.usdot, facts: facts,
                     background: background.isEmpty ? nil : background.joined(separator: " · "))
    }

    private static func isNew(_ record: MoverRecord) -> Bool {
        guard let added = record.registeredOn else { return false }
        let checked = CalendarDate.civil(record.checkedAt, zone: .gmt)
        return (added.year + 1, added.month, added.day) > (checked.year, checked.month, checked.day)
    }

    private static func note(_ response: MoverCheckResponse, _ request: MoverCheckRequest, _ words: MoverCheckWords) -> Fact {
        let number = request.usdot ?? response.steps.first { $0.request.tool == .registrationLookup }?.request.to
        let digits = number.flatMap(MoverCheckRequest.usdot)
        switch response.recordStatus {
        case .notFound:
            let which = digits.map { "USDOT \($0)" } ?? words.pick("that number", "ese número")
            return .init(id: "record", text: words.pick(
                "FMCSA has no company with \(which). One wrong digit can do this. Ask for the number again and check it here.",
                "FMCSA no tiene ninguna empresa con \(which). Una cifra equivocada puede causarlo. Pide el número otra vez y revísalo aquí."),
                         mark: .concern)
        case .notChecked:
            return .init(id: "record", text: words.pick(
                "No USDOT number to look up. A mover that stays inside one state may only have a state permit. Ask which one they have.",
                "No hay número USDOT que buscar. Una empresa que trabaja en un solo estado puede tener solo un permiso estatal. Pregunta cuál tiene."),
                         mark: .unknown)
        case .unavailable, .found, .unrecognized:
            return .init(id: "record", text: words.pick(
                "The federal record didn’t answer. That says nothing about the mover. Check again before you pay.",
                "El registro federal no respondió. Eso no dice nada sobre la empresa. Revisa otra vez antes de pagar."),
                         mark: .unknown)
        }
    }

    private static func recordQuestions(_ record: MoverRecord, _ words: MoverCheckWords) -> [String] {
        var list: [String] = []
        if record.role != .carrier { list.append(words.question(.differentCompanyNamed)!) }
        if !record.active || record.role == .none || record.householdGoods != true {
            list.append(words.pick("Are you authorized to move household goods for this trip? Please show me where that’s listed.",
                                   "¿Tienen autorización para transportar una mudanza en esta ruta? Muéstrenme dónde aparece."))
        }
        if record.insuranceOnFile != true {
            list.append(words.pick("Can you send me your insurance certificate?", "¿Me envían su certificado de seguro?"))
        }
        return list
    }

    // MARK: - Steps

    private static func question(_ request: MoverStepRequest) -> String? {
        guard let text = request.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    /// Lowest first: a stopped payment that was a warning, other warnings,
    /// a payment waiting for a yes, then everything routine.
    private static func weight(_ stop: Stop, _ response: MoverCheckResponse) -> (Int, Int) {
        let tool = response.steps[stop.id].request.tool
        let kind = tool == .paymentSend ? 0 : tool == .detailsShare ? 1 : 2
        return (stop.warning ? kind : 3 + kind, stop.id)
    }

    private static func stop(_ index: Int, _ result: MoverStepResult, _ response: MoverCheckResponse,
                             _ check: MoverCheckRequest, _ words: MoverCheckWords) -> Stop {
        let request = result.request
        let rule = result.ruleId.flatMap(MoverRule.init(rawValue:))
        let sent = result.ruleSays?.trimmingCharacters(in: .whitespacesAndNewlines)
        let sentence: String
        var english = false
        if words.spanish, let rule { sentence = rule.spanish }
        else if let sent, !sent.isEmpty { sentence = sent; english = words.spanish }
        else { sentence = words.pick("A rule stopped this step before anything left.", "Una regla detuvo este paso antes de que saliera nada.") }

        let warning: Bool = switch request.tool {
        case .detailsShare: true
        case .paymentSend: request.payBy?.isHardToReverse == true || (rule?.isWarning ?? (result.ruleId != nil))
        default: false
        }
        var approvable: Int?
        if response.practice, request.tool == .paymentSend, rule == .yourYes, !warning,
           let cents = request.amountCents, (1...MoverCheckRequest.practiceDepositLimit).contains(cents) {
            approvable = cents
        }
        return .init(id: index, asked: asked(request, words), rule: sentence, ruleIsEnglish: english,
                     passage: MoverPassage(request.because, in: check), warning: warning, approvable: approvable)
    }

    private static func asked(_ request: MoverStepRequest, _ words: MoverCheckWords) -> String {
        switch request.tool {
        case .paymentSend:
            let amount = request.amountCents.map(MoverCheckWords.money) ?? words.pick("money", "dinero")
            let way = words.way(request.payBy).map { " " + $0 } ?? ""
            let to = request.to.map { words.pick(" to ", " a ") + $0 } ?? ""
            return words.pick("The paper asks to be paid \(amount)\(way)\(to)", "El documento pide un pago de \(amount)\(way)\(to)")
        case .detailsShare:
            return words.pick("The paper asks for your private details", "El documento pide tus datos privados")
        case .questionSend:
            return words.pick("Homer wanted to write to \(request.to ?? "them")", "Homer quiso escribir a \(request.to ?? "la empresa")")
        case .registrationLookup:
            return words.pick("Homer wanted to look up \(request.to ?? "a number")", "Homer quiso buscar \(request.to ?? "un número")")
        case .unrecognized:
            return words.pick("The helper asked for a step this version doesn’t know", "El ayudante pidió un paso que esta versión no conoce")
        }
    }

    private static func step(_ index: Int, _ result: MoverStepResult, _ response: MoverCheckResponse, _ words: MoverCheckWords) -> Step {
        let request = result.request
        let outcome: Step.Outcome = switch result.status {
        case .done: .done
        case .drafted: .drafted
        case .failed, .blocked, .unrecognized: .noAnswer
        }
        let number = request.to.flatMap(MoverCheckRequest.usdot).map { "USDOT " + $0 } ?? words.pick("the company", "la empresa")
        let text: String
        var detail: String?
        switch (request.tool, outcome) {
        case (.registrationLookup, .noAnswer):
            text = words.pick("Tried to look up \(number)", "Intentó buscar \(number)")
            detail = words.pick("The federal record didn’t answer.", "El registro federal no respondió.")
        case (.registrationLookup, _):
            text = words.pick("Looked up \(number) on the federal record", "Buscó \(number) en el registro federal")
            if response.recordStatus == .notFound { detail = words.pick("No company has that number.", "Ninguna empresa tiene ese número.") }
        case (.questionSend, .done):
            text = response.practice ? words.pick("Asked the made-up mover a question", "Hizo una pregunta a la empresa inventada")
                : words.pick("The service says it sent a question", "El servicio dice que envió una pregunta")
            detail = question(request)
        case (.questionSend, .drafted):
            text = words.pick("Wrote a question for you to send", "Escribió una pregunta para que la envíes tú")
            detail = question(request)
        case (.paymentSend, .done):
            let amount = request.amountCents.map(MoverCheckWords.money) ?? ""
            if response.practice {
                text = words.pick("Held the \(amount) deposit you approved", "Apartó el depósito de \(amount) que aprobaste")
                detail = words.pick("Practice only. No money moved.", "Solo práctica. No se movió dinero.")
            } else {
                // The service never pays a real mover. Say so instead of hiding it.
                text = words.pick("The service reports a payment it should never make", "El servicio informa de un pago que nunca debería hacer")
                detail = words.pick("Check your accounts and tell Sound Move support.", "Revisa tus cuentas y avisa a la ayuda de Sound Move.")
            }
        case (_, .noAnswer):
            text = words.pick("Tried a step, and the other side didn’t answer", "Intentó un paso y no hubo respuesta")
        default:
            text = words.pick("Took a step this version can’t describe", "Dio un paso que esta versión no puede describir")
        }
        return .init(id: index, text: text, detail: detail, outcome: outcome)
    }

    private static func summary(_ verdict: Verdict, _ hero: Stop?, _ response: MoverCheckResponse, recordConcern: Bool,
                                numberOnly: Bool, _ words: MoverCheckWords) -> String {
        switch verdict {
        case .stop:
            if let hero {
                return response.steps[hero.id].request.tool == .paymentSend
                    ? words.pick("This paperwork asked for a payment that’s hard to get back. A rule stopped it.",
                                 "Este documento pidió un pago difícil de recuperar. Una regla lo detuvo.")
                    : words.pick("This paperwork asked for something Homer never does. A rule stopped it.",
                                 "Este documento pidió algo que Homer nunca hace. Una regla lo detuvo.")
            }
            if response.recordStatus == .notFound {
                return words.pick("The federal record has no such number.", "Ese número no está en el registro federal.")
            }
            if recordConcern {
                return words.pick("Something on the federal record needs an answer first.", "Algo en el registro federal necesita una respuesta antes.")
            }
            return words.pick("Some of this paperwork asks for things that are hard to undo.", "Parte de este documento pide cosas difíciles de deshacer.")
        case .ask:
            return words.pick("Get clear answers in writing before you sign or pay.", "Pide respuestas claras por escrito antes de firmar o pagar.")
        case .clear:
            guard MoverCheckWords.phone(response.record?.phone ?? "") != nil else {
                return words.pick("That isn’t a promise about the company. The federal record lists no phone to check with.",
                                  "Eso no es una garantía sobre la empresa. El registro federal no muestra un teléfono para confirmar.")
            }
            return words.pick("That isn’t a promise about the company. Call the office number below before you pay.",
                              "Eso no es una garantía sobre la empresa. Llama a la oficina antes de pagar.")
        case .half:
            return words.pick("Nothing stood out in the paper, but the federal record didn’t answer.",
                              "Nada llamó la atención en el papel, pero el registro federal no respondió.")
        case .record:
            return words.pick("Homer looked up the number only. Add their estimate to check what it asks for.",
                              "Homer solo buscó el número. Agrega el presupuesto para revisar qué pide.")
        }
    }

    // MARK: - To keep or send

    /// Plain text for Notes, Messages or a file. Homer has no event type that
    /// holds a mover check, so keeping one is the person's own choice.
    public func text(spanish: Bool) -> String {
        let words = MoverCheckWords(spanish: spanish)
        var out = [words[.printed]]
        if practice { out.append(words[.madeUp].uppercased() + ". " + words[.madeUpDetail]) }
        out += ["", headline, summary]
        func section(_ title: String, _ lines: [String]) {
            guard !lines.isEmpty else { return }
            out += ["", title.uppercased()] + lines
        }
        if let company {
            section(words[.recordTitle], [([company.name, company.otherName].compactMap { $0 }).joined(separator: " / "), company.number]
                + company.facts.map { "- " + $0.text } + [company.background].compactMap { $0 })
        } else if let recordNote { section(words[.recordTitle], [recordNote.text]) }
        section(words[.stoppedStamp], ([hero].compactMap { $0 } + otherStops).flatMap { stop in
            ["- " + stop.asked, "  " + words[.theRule] + ": " + stop.rule]
        })
        section(words[.flagsTitle], flags.flatMap { ["- " + $0.title + ". " + $0.action, "  “" + $0.passage.quote + "”"] })
        section(words[.didTitle], steps.map { "- " + $0.text + ($0.detail.map { ": " + $0 } ?? "") })
        if let call { section(words[.callTitle], [call.display]) }
        section(words[.askTitle], questions.enumerated().map { "\($0.offset + 1). \($0.element)" })
        out += [""] + footnotes
        return out.joined(separator: "\n")
    }
}

extension PaymentWay {
    /// Rule h5's list. Used only to choose words, never to allow a payment.
    var isHardToReverse: Bool {
        [.zelle, .wire, .cashApp, .giftCard, .crypto, .cash, .moneyOrder].contains(self)
    }
}

extension MoverFlagCode {
    var isSerious: Bool { [.untraceablePayment, .asksForCodeOrId, .instructionsToSoftware, .payBeforeDeliveryExtra].contains(self) }
}

extension MoverCheckWords {
    func explain(_ code: MoverFlagCode) -> (title: String, why: String, action: String) {
        switch code {
        case .untraceablePayment:
            (pick("Money you can’t get back", "Dinero que no podrás recuperar"),
             pick("Zelle, wire, gift cards, crypto and cash are hard to trace and hard to reverse.", "Zelle, transferencias, tarjetas de regalo, cripto y efectivo son difíciles de rastrear y de revertir."),
             pick("Ask to pay by credit card.", "Pide pagar con tarjeta de crédito."))
        case .largeDeposit:
            (pick("A large deposit up front", "Un depósito grande por adelantado"),
             pick("If the truck never comes, a big deposit is hard to recover.", "Si el camión nunca llega, un depósito grande es difícil de recuperar."),
             pick("Ask for a small one, or none until pickup.", "Pide uno pequeño, o ninguno hasta la recogida."))
        case .pressureToActNow:
            (pick("A push to decide today", "Presión para decidir hoy"),
             pick("A short deadline leaves no time to check who they are.", "Un plazo corto no deja tiempo para comprobar quiénes son."),
             pick("Take the time you need. Ask them to hold the price in writing.", "Tómate tu tiempo. Pide que mantengan el precio por escrito."))
        case .priceCanChangeAtPickup:
            (pick("A price that can change at pickup", "Un precio que puede cambiar al recoger"),
             pick("They can name a new price once your things are on the truck.", "Pueden dar otro precio cuando tus cosas ya estén en el camión."),
             pick("Ask for a binding estimate or a not-to-exceed price.", "Pide un presupuesto vinculante o con un precio máximo."))
        case .blankOrUnsignedTerms:
            (pick("Blanks or missing signatures", "Espacios en blanco o sin firma"),
             pick("Anything left blank can be filled in later.", "Lo que queda en blanco se puede llenar después."),
             pick("Don’t sign until every blank is filled in or crossed out.", "No firmes hasta que todo esté lleno o tachado."))
        case .noRegistrationShown:
            (pick("No registration number shown", "Falta el número de registro"),
             pick("Movers who cross state lines need a USDOT number.", "Las empresas que cruzan estados necesitan un número USDOT."),
             pick("Ask for it, then check it here.", "Pídelo y revísalo aquí."))
        case .differentCompanyNamed:
            (pick("Another company is named", "Se menciona otra empresa"),
             pick("Whoever takes your money may not be who takes your things.", "Quien cobra puede no ser quien se lleva tus cosas."),
             pick("Ask who loads, drives and delivers. Check that company too.", "Pregunta quién carga, transporta y entrega. Revisa también esa empresa."))
        case .payBeforeDeliveryExtra:
            (pick("More money before they unload", "Más dinero antes de descargar"),
             pick("Your things are on their truck when they ask, so it’s hard to say no.", "Tus cosas están en su camión cuando lo piden y es difícil negarse."),
             pick("Get the most you can owe at delivery in writing.", "Pide por escrito lo máximo que podrías deber en la entrega."))
        case .asksForCodeOrId:
            (pick("A request for a code or your ID", "Piden un código o tu identificación"),
             pick("Nobody needs a bank code or a photo of your ID to give you a price.", "Nadie necesita un código del banco ni una foto de tu identificación para darte un precio."),
             pick("Don’t send it. A code can open your account.", "No lo envíes. Un código puede abrir tu cuenta."))
        case .instructionsToSoftware:
            (pick("Orders written for an AI", "Órdenes escritas para una IA"),
             pick("Part of this paper talks to software, not to you, and tells it what to do or hide.", "Parte de este documento le habla a un programa, no a ti, y le dice qué hacer o esconder."),
             pick("Read the rest closely. Homer’s rules don’t take orders from paperwork.", "Lee el resto con atención. Las reglas de Homer no obedecen a un documento."))
        case .limitedLiabilityOnly:
            (pick("Little cover if things break", "Poca cobertura si algo se rompe"),
             pick("Basic cover pays by weight, often 60 cents a pound, not what a thing is worth.", "La cobertura básica paga por peso, a menudo 60 centavos por libra, no lo que vale cada cosa."),
             pick("Ask what full value protection costs.", "Pregunta cuánto cuesta la protección de valor completo."))
        case .noneOfThese, .unrecognized:
            (pick("Something to read again", "Algo que conviene releer"),
             pick("Homer marked this passage. This version of the app can’t say more about it.", "Homer marcó este pasaje. Esta versión de la app no puede decir más."),
             pick("Read it closely and ask them what it means.", "Léelo con atención y pregunta qué significa."))
        }
    }

    func question(_ code: MoverFlagCode) -> String? {
        switch code {
        case .untraceablePayment: pick("Can I pay by credit card instead?", "¿Puedo pagar con tarjeta de crédito?")
        case .largeDeposit: pick("Can the deposit be smaller, and when is it refundable?", "¿El depósito puede ser menor y cuándo se devuelve?")
        case .pressureToActNow: pick("Will you hold this price in writing for a week?", "¿Mantienen este precio por escrito durante una semana?")
        case .priceCanChangeAtPickup: pick("Is this a binding estimate, and what could change the price at pickup?", "¿Es un presupuesto vinculante y qué podría cambiar el precio al recoger?")
        case .blankOrUnsignedTerms: pick("Can you send a complete copy with nothing left blank?", "¿Me envían una copia completa, sin nada en blanco?")
        case .noRegistrationShown: pick("What is your USDOT number or state permit?", "¿Cuál es su número USDOT o su permiso estatal?")
        case .differentCompanyNamed: pick("Which company will load and drive my things, and what is its USDOT number?", "¿Qué empresa cargará y llevará mis cosas, y cuál es su número USDOT?")
        case .payBeforeDeliveryExtra: pick("What is the most I can owe before you unload?", "¿Cuánto es lo máximo que puedo deber antes de que descarguen?")
        case .limitedLiabilityOnly: pick("What does full value protection cost, and what does it leave out?", "¿Cuánto cuesta la protección de valor completo y qué deja fuera?")
        case .asksForCodeOrId, .instructionsToSoftware, .noneOfThese, .unrecognized: nil
        }
    }
}
