import Foundation
import HomerDomain
import Testing

@Suite struct PaymentHelpSessionTests {
    @Test func aRemovedOfferIsDifferentFromNoMove() {
        let now = Date()
        let unknown = PaymentContext(nil, now: now)
        let stale = PaymentContext(nil, offerID: UUID(), now: now)
        #expect(!unknown.missingOffer && unknown.reminder == nil)
        #expect(stale.missingOffer && stale.company == nil && stale.alert == nil)
        #expect(stale.reminder == PaymentWords()(.gone))
        #expect(PaymentWords(spanish: true)(.gone).contains("ya no está disponible"))
    }

    @Test func switchingLanguageRetainsChoicesButNeverConfirmsARequest() throws {
        var p = PaymentHelpSession()
        let first = p.screen
        p.choose(.cash, true, on: first)
        p.check("No pague por transferencia. Págale al conductor.", on: first)
        #expect(p.review.matches == [.recipient, .transfer])
        #expect(p.review.chosen == [.cash])
        #expect(p.feedback == PaymentGuide.limits)
        let after = p.screen
        p.switchLanguage(on: after)
        p.choose(.code, true, on: first)
        p.changeTask(on: after)
        #expect(!p.recovery && p.spanish)
        #expect(p.review.matches == [.recipient, .transfer] && p.review.chosen == [.cash])
        #expect(p.feedback == p.words(.limits))
        #expect(p.feedback?.contains("Marque solo") == true)
        #expect(p.words(.here) == "¿Qué pasó?")
        p.check("La entrega será el jueves.", on: p.screen)
        #expect(p.feedback == p.words(.none) && p.review.matches == [])
        p.check("No descargamos. " + String(repeating: "á", count: 2048), on: p.screen)
        #expect(p.feedback == p.words(.tooLong) && p.review.matches == nil)
        #expect(p.review.chosen == [.cash])
        p.changeTask(on: p.screen)
        #expect(p.recovery && p.review.chosen.isEmpty && p.feedback == nil)
        let onRecovery = p.screen
        p.check("no descargan", on: onRecovery)
        p.choose(.gift, true, on: onRecovery)
        #expect(p.feedback == nil && p.review.chosen.isEmpty)
        p.reveal(.gift, true, on: onRecovery)
        p.revealMore(.identity, true, on: onRecovery)
        p.revealMore(.report, true, on: onRecovery)
        p.switchLanguage(on: onRecovery)
        p.reveal(.cash, true, on: onRecovery)
        #expect(!p.spanish && p.expanded == [.gift] && p.more == [.identity])
        p.changeTask(on: p.screen)
        #expect(p.more.isEmpty && p.expanded.isEmpty && p.review == .init())
        p.close()
        let old = p.screen
        p.check("mandame el codigo", on: old)
        p.switchLanguage(on: old)
        p.changeTask(on: old)
        p.choose(.hurry, true, on: old)
        #expect(p.closed && p.review == .init() && !p.spanish && !p.recovery)
    }

    @Test func directHelpOverADraftReadsNothingFromIt() throws {
        let input = Data("¡Mándame el código! 817296. Cuenta nueva. Pague ya.".utf8)
        let selected = try IncomingMessage(sharedText: input)
        let bytes = try selected.temporaryCopy()
        #expect(!String(decoding: bytes, as: UTF8.self).contains("817296"))
        let message = try IncomingMessage(temporaryCopy: bytes)
        #expect(message.topics == [.code, .recipient, .hurry])
        let incoming = PaymentHelpSession(spanish: true, message: message)
        #expect(incoming.review.matches == message.topics && incoming.review.chosen.isEmpty)
        var p = PaymentHelpSession(spanish: true, recovery: true, message: message, allowsExcerpt: false)
        #expect(p.review.matches == nil && p.words(.sent).hasPrefix("Contacte ya"))
        p.reveal(.bank, true, on: p.screen)
        p.changeTask(on: p.screen)
        p.check("en efectivo", on: p.screen)
        #expect(p.review == .init() && p.expanded.isEmpty && !p.allowsExcerpt)
        p.choose(.recipient, true, on: p.screen)
        #expect(p.review.chosen == [.recipient])
        p.clear()
        #expect(p.spanish && !p.recovery && p.review == .init())
        #expect(try selected.temporaryCopy() == bytes)
    }

    @Test func allResponsesAndProviderStepsAreAvailableWithoutAMove() throws {
        let en = PaymentWords()
        let es = PaymentWords(spanish: true)
        for row in PaymentTopic.allCases {
            #expect(row.nameES != row.name && row.actionES.count > 48)
            #expect(!row.actionES.contains("http"))
        }
        for method in PaymentRecovery.allCases {
            #expect(method.nameES != method.name && method.actionES.count > 48)
            #expect(!method.actionES.contains("http"))
        }
        #expect(PaymentWords.extra.count == 3)
        for step in PaymentWords.extra {
            #expect(en.step(step) != es.step(step) && es.step(step) != nil)
        }
        #expect(es.step(.first) == nil && es.reference(.here) == nil)
        #expect(es.reference(.report)?.host == "reportefraude.ftc.gov")
        #expect(es.reference(.recover)?.host == "consumidor.ftc.gov")
        #expect(es.reference(.exposedId)?.path == "/databreach")
        #expect(es.reference(.stolenId)?.host == "www.robodeidentidad.gov")
        #expect(es(.flags).contains("en inglés") && es(.blanks).contains("en inglés"))
        for key in PaymentWords.beforeLinks + PaymentWords.afterLinks {
            for text in [en, es] {
                let url = try #require(text.reference(key))
                #expect(url.scheme == "https" && url.user == nil && url.query == nil)
            }
        }
        #expect(en(.verify) == PaymentGuide.verify)
        #expect(en(.limits) == PaymentGuide.limits)
        #expect(es(.truth).contains("aunque no haya salido dinero"))
        #expect(es(.preserve).contains("No pague"))
    }
}
