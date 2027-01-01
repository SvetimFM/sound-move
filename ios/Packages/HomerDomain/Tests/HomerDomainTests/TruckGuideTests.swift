import Foundation
import HomerDomain
import Testing

@Suite struct TruckGuideTests {
    @Test func noRouteOrAProviderNeverLimitsThePublicLineList() throws {
        for route: MoveRoute? in [nil, .unknown, .otherState, .washington, .interstate] {
            let lines = TruckLine.both(for: route)
            #expect(lines.count == 2)
            #expect(Set(lines.map(\.number)) == ["1-888-333-9882", "1-888-368-7238"])
            #expect(Set(lines.compactMap { $0.call?.absoluteString }) == ["tel:1-888-333-9882", "tel:1-888-368-7238"])
            let preferred = lines.filter(\.forRoute).map(\.number)
            if let number = route?.phone {
                #expect(preferred == [number])
                #expect(lines.first?.number == number)
            } else {
                #expect(preferred.isEmpty)
            }
        }
    }

    @Test func timesIncludeZonesAndUseSeparateComplaintPaths() throws {
        let english = TruckGuide()
        let spanish = TruckGuide(spanish: true)
        let rows = TruckLine.both()
        #expect(rows.map { english[$0.hours] } == ["Mon, Wed, Fri · Pacific time", "Mon–Fri · Eastern time"])
        #expect(rows.map { spanish[$0.hours] } == ["Lun, mié, vie · hora del Pacífico", "Lun a vie · hora del Este"])
        #expect(rows.map { spanish[$0.clock] } == ["9:00–12:30 y 13:30–16:00", "8:00–20:00"])
        #expect(english[.waClosed].contains("Tuesdays and Thursdays"))
        #expect(spanish[.waClosed].contains("martes y jueves"))
        for guide in [english, spanish] {
            #expect(guide.site(.waHelp)?.host == "www.utc.wa.gov")
            #expect(guide.site(.federalHelp)?.host == "complaint.fmcsa.dot.gov")
            #expect(guide.site(.federalRefusal) == CarrierHelp.federalRefusal)
            #expect(guide.site(.waHelp) == MoveRoute.washington.complaint)
            #expect(guide.site(.federalHelp) == MoveRoute.interstate.complaint)
            #expect(guide.site(.cityEmergency)?.host == "www.seattle.gov")
            #expect(guide[.danger].contains("911"))
            #expect(guide[.language].contains("Police. Spanish."))
            let links = TruckGuide.Phrase.allCases.compactMap(guide.site)
            #expect(links.count == 6)
            #expect(
                links.allSatisfy { $0.scheme == "https" && $0.query == nil && $0.user == nil && $0.fragment == nil })
        }
        #expect(english.site(.recover)?.host == "consumer.ftc.gov")
        #expect(spanish.site(.recover)?.host == "consumidor.ftc.gov")
    }

    @Test func eachQuestionHasAnImmediateActionAndSpecificScript() throws {
        let english = TruckGuide()
        let spanish = TruckGuide(spanish: true)
        #expect(TruckGuide.topics == [.held, .higher, .crew, .pressure, .sent, .pickup])
        #expect(TruckGuide.evidence == [.details, .agreement, .payment, .refusal, .history])
        #expect(english.response(.limits) == nil)
        for topic in TruckGuide.topics {
            let step = try #require(english.response(topic))
            #expect(step.request.rawValue == topic.rawValue + "Request")
            #expect(step.action.rawValue == topic.rawValue + "Action")
            for key in [topic, step.action, step.request, step.recipient] {
                #expect(!english[key].isEmpty)
                #expect(!spanish[key].isEmpty)
                #expect(english[key] != spanish[key])
            }
            #expect(english[step.request].count < 220)
            #expect(spanish[step.request].count < 220)
        }
        #expect(english[.higherRequest].contains("information only"))
        #expect(spanish[.higherRequest].contains("Solo solicito información"))
        #expect(english[.heldAction].contains("made or offered"))
        #expect(spanish[.heldAction].contains("hecho u ofrecido"))
        #expect(english[.missing].contains("claim"))
        #expect(spanish[.missing].contains("trámite aparte"))
        #expect(spanish[.interpret] == "I need a Spanish interpreter, please.")
        #expect(english.response(.crew)?.recipient == .askOffice)
        #expect(english.response(.pressure)?.recipient == .askOffice)
        #expect(english.response(.sent)?.recipient == .askProvider)
        #expect(english.response(.pickup)?.recipient == .askOffice)
    }
}
