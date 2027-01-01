import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct OpeningActionTests {
    let household = UUID(), place = UUID(), destination = UUID()
    let now = Date(timeIntervalSince1970: 1_900_000_000)

    private var today: CalendarDate { .civil(now) }
    private var context: CommandContext { CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator()) }

    private func room(_ name: String, at other: UUID? = nil) -> RoomProjection {
        .init(id: UUID(), householdId: household, homeId: other ?? place, name: name, kind: .other)
    }

    private func board(_ intent: CaptureIntent?, _ rooms: [RoomProjection] = [], movingIn days: Int? = nil) -> MoveBoard
    {
        let date = days.map { CalendarDateMath.addingDays($0, to: today) }.map {
            DateWindow(earliestOn: $0, latestOn: $0, flexibility: .exact)
        }
        return .init(
            move: MoveProjection(
                id: UUID(), householdId: household, originHomeId: place, destinationHomeId: destination,
                dateWindow: date, captureIntent: intent), rooms: rooms)
    }

    @Test func oneListAndTwoRoomStarts() {
        let kitchen = room("Kitchen")
        let study = room("Study")
        let elsewhere = room("Nursery", at: destination)
        for rooms in [[], [elsewhere], [kitchen], [kitchen, study]] as [[RoomProjection]] {
            let list = board(.haveInventory, rooms).nextStep(today: today)
            #expect(list.destination == .rooms && list.inventory == .list)
            let quick = board(.quickEstimate, rooms).nextStep(today: today)
            let camera = board(.scanHome, rooms).nextStep(today: today)
            #expect(quick.destination == .rooms && camera.destination == .rooms)
            if rooms.count > 1 {
                #expect(quick.inventory == nil && camera.inventory == nil)
                #expect(quick.title == "Choose a room")
            } else if rooms.first == kitchen {
                #expect(quick.inventory == .picks(kitchen) && quick.title.contains("Kitchen"))
                #expect(camera.inventory == .photos(kitchen) && camera.title.contains("Kitchen"))
            } else {
                #expect(quick.inventory == .addRoom && camera.inventory == .addRoom)
            }
        }
        #expect(board(.unrecognized("later")).nextStep(today: today).inventory == nil)
        let offer = board(nil).nextStep(today: today)
        #expect(offer.destination == .movers && offer.inventory == nil)
    }

    @Test func aDateDoesNotChooseTheStageAndAPhaseDoesNotReopenSetup() throws {
        for intent in CaptureIntent.allKnown {
            let original = board(intent, movingIn: 2)
            #expect(original.nextStep(today: today).inventory != nil)
            for day in [-1, 0] {
                let due = board(intent, movingIn: day)
                #expect(due.stage == .planning && due.nextStep(today: today).destination == .truck)
                #expect(due.nextStep(today: today).inventory == nil)
            }
            for phase in MoveStageChangedStage.allKnown where phase != .planning {
                let event = try original.record(.stage(phase), context: context)
                let changed = MoveBoard(move: original.move, events: [event])
                let prompt = changed.nextStep(today: today)
                #expect(prompt.destination == (phase == .closed ? .household : .truck))
                #expect(prompt.inventory == nil)
                #expect(changed.prompts(now: now).count <= 3)
            }
            let box = BoxProjection(
                id: UUID(), householdId: household, homeId: place, roomId: UUID(), number: 1, contentsSummary: "Linen",
                fragile: false, captureIds: [], itemIds: [], custodyByPoint: [:])
            let added = MoveBoard(move: original.move, boxes: [box]).nextStep(today: today)
            #expect(added.inventory == nil && added.destination == .schedule)
        }
    }

    @Test func aDemandIsAQuestionEvenOnPickupDayAndADeliveryProblemStaysSeparate() throws {
        let start = board(nil, movingIn: 0)
        let request = try start.record(
            .money(.extraRequested, .init(amountCents: 198977, currency: "USD"), reason: "Stairs"), context: context)
        let unpaid = MoveBoard(move: start.move, events: [request])
        let focus = unpaid.nextStep(today: today)
        #expect(focus.destination == .money && focus.title.contains("1,989.77"))
        #expect(unpaid.prompts(now: now).isEmpty && unpaid.firstRequest != nil)
        let report = ReleaseReport(
            kind: .noReply, company: nil, basis: .unknown, demanded: nil, offered: nil, paid: nil, note: nil)
        let waiting = try unpaid.record(.release(report), context: context)
        let changed = MoveBoard(move: start.move, events: [request, waiting])
        #expect(changed.nextStep(today: today).destination == .issues)
        #expect(changed.firstRequest == nil && changed.charges.count == 1)
        #expect(changed.prompts(now: now).map(\.title).filter { $0.contains("1,989.77") }.count == 1)
    }

    @Test func singleCityDoesNotChooseARegulator() throws {
        let from = try MoveAddress.locality(city: "Portland")
        let to = try MoveAddress.locality(state: "WA")
        #expect(MoveRoute(from: from, to: to) == .unknown)
        #expect(!MoveRoute.unknown.firstCheck.contains("UTC"))
        #expect(MoveRoute.washington.firstCheck.contains("UTC"))
        #expect(MoveRoute.interstate.firstCheck.contains("FMCSA"))
        #expect(!MoveRoute.otherState.firstCheck.contains("FMCSA"))
        for invalid in ["\u{2028}WA", "WA\n", "\u{200B}WA"] {
            #expect(throws: MoveAddressError.state) { try MoveAddress.locality(state: invalid) }
        }
    }
}
