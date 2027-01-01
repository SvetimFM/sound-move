import Foundation
import HomerContracts
import HomerData
import HomerDomain
import Testing

@testable import HomerGateway

private let host = URL(string: "https://demo.invalid")!
private let sampleText = ClassERedaction.redact(DocumentText(text: "Example Transfer\nTotal: $300", pageCount: 1))
private let sampleReply = Data(
    #"{"output":{"kind":"quote","confidence":0.98},"verification":{"spans":[],"arithmetic":[],"dates":[]},"attempts":[]}"#
        .utf8)

private struct Operation {
    let store: HouseholdStore
    let document: UUID
    let household: UUID
    let move: UUID
    let token: OnlinePermit
    let device: UUID
    let clock: HLCGenerator
    static let digest = String(repeating: "7", count: 64)

    init() throws {
        let device = UUID()
        let clock = HLCGenerator()
        func next() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let db = try HouseholdStore()
        let events = try Commands.createHousehold(context: next())
        let owner = try #require(events.first?.streamId)
        try db.append(events)
        let opened = try MoveOpening(
            household: owner, origin: MoveAddress.locality(city: "Seattle", state: "WA"),
            destination: MoveAddress.locality(city: "Portland", state: "OR"), date: nil,
            start: .inventory(.quickEstimate), context: next())
        try db.saveOpening(opened)
        let entry = try DocumentCommands.recordDocumentReceived(
            householdId: owner, moveId: opened.id, sha256: Self.digest,
            pageCount: 1, byteCount: 123, channel: .fileImport, receivedAt: Date(), context: next())
        try db.append([entry])
        try db.setDocumentNetwork(true, householdID: owner, documentID: entry.streamId)
        self.device = device
        self.clock = clock
        store = db
        document = entry.streamId
        household = owner
        move = opened.id
        token = try db.authorizeOnline(.quote(document: entry.streamId), householdID: owner, moveID: opened.id)
    }

    func next() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    func permit(_ purpose: OnlinePurpose) throws -> OnlinePermit {
        try store.authorizeOnline(purpose, householdID: household, moveID: move)
    }
    func renew() throws {
        try store.setDocumentNetwork(false, householdID: household, documentID: document)
        try store.setDocumentNetwork(true, householdID: household, documentID: document)
    }
    func stop() throws {
        let settings = try store.onlineSettings()
        try store.setOnlinePaused(true, from: settings)
    }
    func client(using grant: OnlinePermit? = nil, auth: GatewayAuthenticator? = nil) -> GatewayClient {
        .init(
            configuration: .init(baseURL: host, devToken: auth == nil ? "synthetic" : nil),
            permit: grant ?? token, session: StubURLProtocol.makeSession(), authenticator: auth)
    }
    var board: MoveBoard { get throws { try #require(try store.moveBoard(id: move)) } }
}

// Same serialized suite as the other tests using this URLProtocol.
extension GatewayClientTests {
    @Test func noSharedStorageOrRedirectReplayForEitherKindOfRequest() async throws {
        let session = GatewayTransport.session
        let config = session.configuration
        #expect(session !== URLSession.shared)
        #expect(config.urlCache == nil && config.urlCredentialStorage == nil && config.httpCookieStorage == nil)
        #expect(config.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(!config.httpShouldSetCookies && config.httpCookieAcceptPolicy == .never)
        #expect(session.delegate === GatewayTransport.policy)
        for path in ["/v1/auth/attest", "/v1/auth/refresh", "/v1/tasks/extract_quote", "/v1/lookups/fmcsa"] {
            for status in [301, 302, 303, 307, 308] {
                let url = host.appendingPathComponent(path)
                var source = URLRequest(url: url)
                source.httpMethod = "POST"
                source.setValue("Bearer local-test", forHTTPHeaderField: "Authorization")
                source.httpBody = Data("request".utf8)
                let task = session.dataTask(with: source)  // Never started.
                defer { task.cancel() }
                for target in [
                    "https://demo.invalid/other", "https://another.invalid/other", "http://demo.invalid/other",
                ] {
                    let response = try #require(
                        HTTPURLResponse(
                            url: url, statusCode: status, httpVersion: nil,
                            headerFields: ["Location": target]))
                    var next = source
                    next.url = URL(string: target)
                    let decision = await GatewayTransport.policy.urlSession(
                        session, task: task, willPerformHTTPRedirection: response, newRequest: next)
                    #expect(decision == nil)
                }
            }
        }
    }

    @Test func pauseOrWrongPurposePreventsEvenTheFirstHandshake() async throws {
        let operation = try Operation()
        let provider = FakeAppAttestProvider()
        let auth = GatewayAuthenticator(
            appAttest: provider, credentialStore: InMemoryGatewayCredentialStore(),
            baseURL: host, session: StubURLProtocol.makeSession())
        StubURLProtocol.handler = { _ in
            Issue.record("Unexpected handoff")
            return .init(statusCode: 400, body: Data())
        }
        let booking = try operation.permit(.booking(document: operation.document, sha256: Operation.digest))
        let wrong = operation.client(using: booking, auth: auth)
        await #expect(throws: OnlineAccessError.purpose) { try await wrong.extractQuote(sampleText) }
        let lookup = FmcsaLookupInput(usdot: "1234567", mcNumber: nil)
        await #expect(throws: OnlineAccessError.purpose) { try await wrong.lookupFmcsa(lookup) }
        // An approved PDF with no verified number supplies no authority to look one up.
        let client = operation.client(auth: auth)
        await #expect(throws: OnlineAccessError.changed) { try await client.lookupFmcsa(lookup) }
        try operation.stop()
        await #expect(throws: OnlineAccessError.paused) { try await client.classifyDocument(sampleText) }
        #expect(provider.generateKeyCallCount == 0)
        #expect(StubURLProtocol.lastRequest == nil)
    }

    @Test func regrantWhileAttestingCannotSendTextFromEarlierRequest() async throws {
        let operation = try Operation()
        let provider = FakeAppAttestProvider()
        let auth = GatewayAuthenticator(
            appAttest: provider, credentialStore: InMemoryGatewayCredentialStore(),
            baseURL: host, session: StubURLProtocol.makeSession())
        var paths = [String]()
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            paths.append(path)
            switch path {
            case "/v1/auth/challenge":
                return .init(
                    statusCode: 200,
                    body: Data(#"{"challenge":"synthetic","expiresAt":"2030-01-01T00:05:00.000Z"}"#.utf8))
            case "/v1/auth/attest":
                do { try operation.renew() } catch { Issue.record(error) }
                return .init(
                    statusCode: 200,
                    body: Data(
                        #"{"accessToken":"fake","accessExpiresAt":"2099-01-01T00:30:00.000Z","refreshCredential":"fake-1"}"#
                            .utf8))
            default: return .init(statusCode: 200, body: sampleReply)
            }
        }
        let old = operation.client(auth: auth)
        await #expect(throws: OnlineAccessError.changed) { try await old.classifyDocument(sampleText) }
        #expect(paths == ["/v1/auth/challenge", "/v1/auth/attest"])
        let latest = try operation.permit(.quote(document: operation.document))
        let accepted = try await operation.client(using: latest, auth: auth).classifyDocument(sampleText)
        #expect(accepted.output.kind == .quote)
        #expect(paths.last == "/v1/tasks/classify_document" && paths.count == 3)
    }

    @Test func pausingAtTheChallengeStopsAttestationAndDoesNotCreateProviderBackoff() async throws {
        let operation = try Operation()
        let provider = FakeAppAttestProvider()
        let auth = GatewayAuthenticator(
            appAttest: provider, credentialStore: InMemoryGatewayCredentialStore(),
            baseURL: host, session: StubURLProtocol.makeSession())
        var paths = [String]()
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            paths.append(path)
            switch path {
            case "/v1/auth/challenge":
                if paths.count == 1 {
                    do { try operation.stop() } catch { Issue.record(error) }
                }
                return .init(
                    statusCode: 200,
                    body: Data(#"{"challenge":"synthetic","expiresAt":"2030-01-01T00:05:00.000Z"}"#.utf8))
            case "/v1/auth/attest":
                return .init(
                    statusCode: 200,
                    body: Data(
                        #"{"accessToken":"fake","accessExpiresAt":"2099-01-01T00:30:00.000Z","refreshCredential":"fake-1"}"#
                            .utf8))
            default: return .init(statusCode: 200, body: sampleReply)
            }
        }
        let first = operation.client(auth: auth)
        await #expect(throws: GatewayError.cancelled) { try await first.classifyDocument(sampleText) }
        #expect(paths == ["/v1/auth/challenge"])
        #expect(provider.attestKeyCallCount == 0)
        let stop = try operation.store.onlineSettings()
        try operation.store.setOnlinePaused(false, from: stop)
        try operation.renew()
        let fresh = try operation.permit(.quote(document: operation.document))
        _ = try await operation.client(using: fresh, auth: auth).classifyDocument(sampleText)
        #expect(
            paths == ["/v1/auth/challenge", "/v1/auth/challenge", "/v1/auth/attest", "/v1/tasks/classify_document"])
    }

    @Test func permissionWithdrawnAtRefreshSuppressesRetryAfter401() async throws {
        let operation = try Operation()
        let auth = GatewayAuthenticator(
            appAttest: FakeAppAttestProvider(), credentialStore: InMemoryGatewayCredentialStore(),
            baseURL: host, session: StubURLProtocol.makeSession())
        var paths = [String]()
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            paths.append(path)
            switch path {
            case "/v1/auth/challenge":
                return .init(
                    statusCode: 200,
                    body: Data(#"{"challenge":"synthetic","expiresAt":"2030-01-01T00:05:00.000Z"}"#.utf8))
            case "/v1/auth/attest":
                return .init(
                    statusCode: 200,
                    body: Data(
                        #"{"accessToken":"one","accessExpiresAt":"2099-01-01T00:30:00.000Z","refreshCredential":"fake-1"}"#
                            .utf8))
            case "/v1/auth/refresh":
                do { try operation.stop() } catch { Issue.record(error) }
                return .init(
                    statusCode: 200,
                    body: Data(
                        #"{"accessToken":"two","accessExpiresAt":"2099-01-01T00:30:00.000Z","refreshCredential":"fake-2"}"#
                            .utf8))
            default: return .init(statusCode: 401, body: Data())
            }
        }
        let first = operation.client(auth: auth)
        await #expect(throws: OnlineAccessError.paused) { try await first.extractQuote(sampleText) }
        #expect(
            paths == [
                "/v1/auth/challenge", "/v1/auth/attest", "/v1/tasks/extract_quote", "/v1/auth/challenge",
                "/v1/auth/refresh",
            ])
    }

    @Test func aReplyAfterDeletionIsDiscardedEvenIfItDecodedSuccessfully() async throws {
        let operation = try Operation()
        StubURLProtocol.handler = { _ in
            do {
                let event = try DocumentCommands.deleteDocument(
                    householdId: operation.household, documentId: operation.document,
                    context: operation.next())
                try operation.store.append([event])
            } catch { Issue.record(error) }
            return .init(statusCode: 200, body: sampleReply)
        }
        let client = operation.client()
        await #expect(throws: OnlineAccessError.changed) { try await client.classifyDocument(sampleText) }
        #expect(try operation.store.document(id: operation.document) == nil)
    }
}

extension GatewayClientTests {
    @Test func taskPermissionsAreExhaustiveAndPauseInvalidatesAllOfThem() throws {
        let o = try Operation()
        let home = try o.board.move.originHomeId
        let entries = try Commands.addRoom(
            householdId: o.household, homeId: home, name: "Library", kind: .living, context: o.next())
        try o.store.append(entries)
        let room = try #require(try o.board.rooms.first)
        try o.store.append(
            o.board.addList(
                [.init("Desk chair", size: .chair), .init("Office chair", size: .chair)],
                roomID: room.id, acceptDuplicates: false, context: o.next()))
        let item = try #require(try o.board.items.first)
        let (box, event) = try BoxCommands.addBox(
            householdId: o.household, homeId: home, roomId: room.id, number: 1, contentsSummary: "Sample",
            fragile: false, captureIds: [], itemIds: [item.id], context: o.next())
        try o.store.append([event])
        try o.store.append(
            Commands.addCapture(
                householdId: o.household, homeId: home, roomId: room.id,
                moveId: o.move, mediaType: .jpeg, widthPx: 4, heightPx: 4, byteCount: 25, sha256: Operation.digest,
                takenAt: Date(), custodyPoint: .survey, source: .camera, context: o.next()))
        let review = try o.store.scanReview(room: room, moveID: o.move)
        let scan = try review.choose([#require(review.photos.first?.id)], includeMeasurement: false)
        let current = try o.board
        let loose = try #require(current.needsPacking.first)
        let list: [(OnlinePermit, Set<GatewayTask>)] = try [
            (o.token, [.extractQuote, .classifyDocument]),
            (o.permit(.booking(document: o.document, sha256: Operation.digest)), [.extractRentalReservation]),
            (o.permit(.walkthrough(room: room, measurement: nil)), [.walkthroughStep]),
            (o.permit(.inventory(scan)), [.inventoryFromCapture]),
            (o.permit(.guidance(PackingAdviceRequest(current,item:loose,role:.household))), [.packingGuidance]),
            (o.permit(.plan(PackingRequest(current, role: .household))), [.planPacking]),
            (o.permit(.carton(BoxPackingSession(board: current, boxID: box))), [.boxContentsStep]),
        ]
        #expect(Set(list.flatMap { $0.1 }) == Set(GatewayTask.allCases))
        for (permission, expected) in list {
            for task in GatewayTask.allCases {
                let route = GatewayRoute.task(task)
                if expected.contains(task) {
                    try route.check(permission)
                } else {
                    #expect(throws: OnlineAccessError.purpose) { try route.check(permission) }
                }
            }
        }
        try o.stop()
        for (permission, expected) in list {
            for task in expected {
                #expect(throws: OnlineAccessError.paused) { try GatewayRoute.task(task).check(permission) }
            }
        }
    }

    @Test func directRegistryCheckIsForOnePublicIdentifierWithoutGivingAccessToThePDF() async throws {
        let o = try Operation()
        try o.store.setDocumentNetwork(false, householdID: o.household, documentID: o.document)
        var entry = try MoverProfileReview(o.board)
        entry.fields.name = "Fictional Pine Company"
        entry.fields.usdot = "1234567"
        entry.fields.role = .carrier
        entry.fields.origin = .referral
        entry.confirmed = true
        try o.store.saveMoveAction(
            .prospect(.record(entry)), moveID: o.move, householdID: o.household,
            context: o.next(), custody: o.next())
        let b = try o.board
        let query = try FederalQuery(b, #require(b.shortlist.first))
        let grant = try o.permit(.registration(query))
        let client = o.client(using: grant)
        await #expect(throws: OnlineAccessError.purpose) { try await client.extractQuote(sampleText) }
        let other = FmcsaLookupInput(usdot: "1234568", mcNumber: nil)
        await #expect(throws: OnlineAccessError.purpose) { try await client.lookupFmcsa(other) }
        #expect(StubURLProtocol.lastRequest == nil)
        StubURLProtocol.handler = { _ in
            do { try o.stop() } catch { Issue.record(error) }
            return .init(statusCode: 200, body: Data())
        }
        await #expect(throws: OnlineAccessError.paused) { try await client.lookupFmcsa(query.input) }
        #expect(StubURLProtocol.lastRequest?.url?.path == "/v1/lookups/fmcsa")
        #expect(try o.store.onlineSettings().documents.isEmpty)
    }

    @Test func cancelledCallerCannotBeginARevivedRequest() async throws {
        let operation = try Operation()
        let client = operation.client()
        let result = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await client.classifyDocument(sampleText)
        }
        await #expect(throws: GatewayError.cancelled) { try await result.value }
        #expect(StubURLProtocol.lastRequest == nil)
    }
}

extension GatewayClientTests {
    @Test func walkthroughPermitBindsTheOriginalChoicesBeforeTheFirstByte() async throws {
        let op = try Operation()
        let home = try op.board.move.originHomeId
        try op.store.append(
            Commands.addRoom(
                householdId: op.household, homeId: home, name: "A private room name", kind: .living, context: op.next())
        )
        let room = try #require(try op.board.rooms.first)
        try op.store.append(
            op.board.addList(
                [.init("Reading chair", size: .chair)], roomID: room.id,
                acceptDuplicates: false, context: op.next()))
        let basis = try op.store.walkthroughRoom(room, moveID: op.move)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let files = try CaptureBlobStore(directory: dir, keyStore: InMemoryHouseholdKeyStore())
        let opening = try await op.store.openWalkthrough(basis, sharing: .init(), files: files)
        let withNames = try await op.store.openWalkthrough(basis, sharing: .init(itemNames: true), files: files)
        func input(_ start: WalkthroughSession) throws -> WalkthroughStep.Input {
            let samples = WalkthroughSessionEngine.addFrame(
                start, data: Data([1, 2, 3]).base64EncodedString(), keyframeId: UUID())
            let step = try #require(WalkthroughSessionEngine.beginStep(samples))
            return step.request.input
        }
        let approved = try input(opening.initial)
        let named = try input(withNames.initial)
        #expect(approved.knownItems.isEmpty && approved.roomLabel == "Room")
        #expect(named.knownItems.map(\.label) == ["Reading chair"])
        try opening.permit.requireWalkthrough(approved)
        try withNames.permit.requireWalkthrough(named)
        func altered(
            _ label: String = "Room", kind: RoomKind = .living, items: [WalkthroughStep.KnownItem] = [],
            measurement: RoomPlanSummary? = nil
        ) -> WalkthroughStep.Input {
            .init(
                roomKind: kind, roomLabel: label, stepIndex: 0, frames: approved.frames, knownItems: items,
                guidanceHistory: [], answers: [], notes: [], roomPlanSummary: measurement)
        }
        let extra = WalkthroughStep.KnownItem(
            ref: "prior-0", label: "New name", category: .furniture, quantity: 1, status: .proposed)
        let unapproved = [
            named, altered(room.name), altered(kind: .bedroom),
            altered(items: [extra]), altered(measurement: .init(dimensions: nil, surfaces: [], objects: [])),
        ]
        let client = op.client(using: opening.permit)
        for attempt in unapproved {
            await #expect(throws: OnlineAccessError.purpose) { try await client.step(attempt) }
        }
        let renamed = WalkthroughStep.KnownItem(
            ref: "prior-0", label: "Changed", category: .furniture, quantity: 1, status: .confirmed)
        #expect(throws: OnlineAccessError.purpose) {
            try withNames.permit.requireWalkthrough(altered(items: [renamed]))
        }
        let unbound = try op.permit(.walkthrough(room: room, measurement: nil))
        for other in [unbound, op.token] {
            await #expect(throws: OnlineAccessError.purpose) { try await op.client(using: other).step(approved) }
        }
        try op.stop()
        await #expect(throws: OnlineAccessError.paused) { try await client.step(approved) }
        #expect(StubURLProtocol.lastRequest == nil)
    }
}

extension GatewayClientTests {
    @Test func onlySendThisCartonsPlanAndNeverATypedDescription() async throws {
        let o = try Operation()
        let home = try o.board.move.originHomeId
        try o.store.append(
            Commands.addRoom(
                householdId: o.household, homeId: home, name: "Top floor", kind: .living, context: o.next()))
        let room = try #require(try o.board.rooms.first)
        try o.store.append(
            o.board.addList(
                [.init("Bookcase", size: .chair), .init("Tray", size: .chair)],
                roomID: room.id, acceptDuplicates: false, context: o.next()))
        let items = try o.board.items
        let a = try #require(items.first)
        let b = try #require(items.last)
        func open(_ number: Int, _ id: UUID) throws -> UUID {
            let (box, event) = try BoxCommands.addBox(
                householdId: o.household, homeId: home, roomId: room.id,
                number: number, contentsSummary: "Private resident label", fragile: false, captureIds: [],
                itemIds: [id], context: o.next())
            try o.store.append([event])
            return box
        }
        let one = try open(4, a.id)
        let two = try open(5, b.id)
        let source = try BoxPackingSession(board: o.board, boxID: one)
        let quiet = try source.camera(includingPlan: false)
        let withPlan = try source.camera(includingPlan: true)
        let other = try BoxPackingSession(board: o.board, boxID: two).camera(includingPlan: true)
        let scoped = try o.permit(.carton(quiet))
        let client = o.client(using: scoped)
        let data = Self.cameraFixture() + Data("PRIVATE MARKER".utf8)
        let image = (id: UUID(), bytes: data)
        let expected = try PreparedBoxStep(session: quiet, frames: [image])
        for stranger in [other, withPlan, try source.camera(includingPlan: false)] {
            let request = try PreparedBoxStep(session: stranger, frames: [image])
            await #expect(throws: OnlineAccessError.purpose) { try await client.boxContentsStep(request) }
        }
        await #expect(throws: OnlineAccessError.purpose) { try await o.client().boxContentsStep(expected) }
        #expect(StubURLProtocol.lastRequest == nil)
        let reply = try HomerJSON.encoder.encode(expected.sampleResponse())
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: reply) }
        _ = try await client.boxContentsStep(expected)
        let bytes = Self.readAll(try #require(StubURLProtocol.lastRequest?.httpBodyStream))
        let wire = String(decoding: bytes, as: UTF8.self)
        let input = try HomerJSON.decoder.decode(BoxContentsStepInput.self, from: bytes)
        #expect(input.planned.isEmpty && input.boxNumber == 4)
        for field in [
            "Private resident label", room.name, one.uuidString, image.id.uuidString,
            quiet.id.uuidString, o.household.uuidString, "PRIVATE MARKER", a.label, b.label,
        ] {
            #expect(!wire.contains(field))
        }
        #expect(!wire.contains("\\/"))
        let plan = try PreparedBoxStep(session: withPlan, frames: [image])
        let authorized = try o.permit(.carton(withPlan))
        _ = try await o.client(using: authorized).boxContentsStep(plan)
        let sent = Self.readAll(try #require(StubURLProtocol.lastRequest?.httpBodyStream))
        let restored = try HomerJSON.decoder.decode(BoxContentsStepInput.self, from: sent)
        #expect(restored.planned.map(\.label) == [a.label] && restored.planned == withPlan.planPreview.entries)
        try o.stop()
        await #expect(throws: OnlineAccessError.self) { try await o.client(using: authorized).boxContentsStep(plan) }
    }
}

extension Operation {
    fileprivate func packingRoom() throws -> MoveBoard {
        let origin = try board.move.originHomeId
        let room = try Commands.addRoom(
            householdId: household, homeId: origin, name: "Private kitchen", kind: .kitchen, context: next())
        try store.append(room)
        let place = try #require(try board.rooms.first)
        let entries = try board.addList(
            [.init("Blue bowls", size: .dish), .init("Travel mugs", size: .dish)], roomID: place.id,
            acceptDuplicates: false, context: next())
        try store.append(entries)
        return try board
    }
}

extension GatewayClientTests {
    @Test func anApprovalCannotBeReusedForAnotherLabelSameFactsOrAPhoto() async throws {
        let op = try Operation()
        let b = try op.packingRoom()
        let item = try #require(b.needsPacking.first)
        let other = try #require(b.needsPacking.last)
        let reviewed = try PackingAdviceRequest(b, item: item, role: .mover)
        let permission = try op.permit(.guidance(reviewed))
        let provider = FakeAppAttestProvider()
        let auth = GatewayAuthenticator(
            appAttest: provider, credentialStore: InMemoryGatewayCredentialStore(), baseURL: host,
            session: StubURLProtocol.makeSession())
        let client = op.client(using: permission, auth: auth)
        StubURLProtocol.handler = { _ in
            Issue.record("No credential or upload is expected")
            return .init(statusCode: 400, body: Data())
        }
        let same = try PackingAdviceRequest(b, item: item, role: .mover)
        #expect(same.value == reviewed.value && same.id != reviewed.id)
        for wrong in [
            same,
            try PackingAdviceRequest(b, item: item, role: .mover, includeName: true),
            try PackingAdviceRequest(b, item: item, role: .household),
            try PackingAdviceRequest(b, item: other, role: .mover),
        ] {
            await #expect(throws: OnlineAccessError.purpose) {
                try await client.packingGuidance(PreparedPackingGuidanceInput(wrong))
            }
        }
        let good = PreparedPackingGuidanceInput(reviewed)
        for photo: Data? in [nil, Self.cameraFixture()] {
            let unbound = try PackingGuidanceImagePrep.prepareInput(
                item: good.value.item, roomKind: good.value.roomKind, whoPacks: good.value.whoPacks,
                moveDateWindow: good.value.moveDateWindow, plaintextPhoto: photo)
            if photo == nil { #expect(unbound.value == good.value) } else { #expect(unbound.value.item.photo != nil) }
            await #expect(throws: OnlineAccessError.purpose) { try await client.packingGuidance(unbound) }
        }
        let plan = try PackingRequest(b, role: .mixed)
        let scoped = try op.permit(.plan(plan))
        let planner = op.client(using: scoped, auth: auth)
        await #expect(throws: OnlineAccessError.purpose) { try await planner.packingGuidance(good) }
        await #expect(throws: OnlineAccessError.purpose) { try await client.planPacking(plan) }
        for wrong in [
            try PackingRequest(b, role: .mixed), try PackingRequest(b, roomID: item.roomId, role: .mixed),
            try PackingRequest(b, role: .household), try PackingRequest(b, role: .mixed, includeNames: [item.id]),
        ] {
            await #expect(throws: OnlineAccessError.purpose) { try await planner.planPacking(wrong) }
        }
        #expect(StubURLProtocol.lastRequest == nil && provider.generateKeyCallCount == 0)
        let response = try HomerJSON.encoder.encode(FakeGatewayClient.packingGuidanceResponse(for: good.value))
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: response) }
        let answer = try await op.client(using: permission).packingGuidance(good)
        #expect(answer.output.actions.count == 1)
        let bytes = Self.readAll(try #require(StubURLProtocol.lastRequest?.httpBodyStream))
        #expect(try HomerJSON.decoder.decode(PackingGuidanceInput.self, from: bytes) == reviewed.value)
        let json = String(decoding: bytes, as: UTF8.self).lowercased()
        for field in [
            "blue bowls", "private kitchen", item.id.uuidString, reviewed.id.uuidString, op.move.uuidString,
            op.household.uuidString,
        ] {
            #expect(!json.contains(field.lowercased()))
        }
    }

    @Test func changingTheLineOrRegrantingPermissionWhileAResponseIsInFlightDiscardsIt() async throws {
        let op = try Operation()
        let board = try op.packingRoom()
        let item = try #require(board.needsPacking.first)
        let reviewed = try PackingAdviceRequest(board, item: item, role: .household)
        let permit = try op.permit(.guidance(reviewed))
        let reply = try HomerJSON.encoder.encode(FakeGatewayClient.packingGuidanceResponse(for: reviewed.value))
        StubURLProtocol.handler = { _ in
            do {
                let change = try board.record(.task(MoveBoard.packedKey(item.id), done: true), context: op.next())
                try op.store.append([change])
            } catch { Issue.record(error) }
            return .init(statusCode: 200, body: reply)
        }
        await #expect(throws: PackingPlanError.stale) {
            try await op.client(using: permit).packingGuidance(.init(reviewed))
        }
        let fresh = try PackingRequest(op.board, role: .household)
        #expect(fresh.count == 1)
        let approval = try op.permit(.plan(fresh))
        let plan = try HomerJSON.encoder.encode(fresh.demoResponse())
        StubURLProtocol.handler = { _ in
            do {
                try op.stop()
                try op.store.setOnlinePaused(false, from: op.store.onlineSettings())
            } catch { Issue.record(error) }
            return .init(statusCode: 200, body: plan)
        }
        await #expect(throws: OnlineAccessError.changed) { try await op.client(using: approval).planPacking(fresh) }
    }
}
