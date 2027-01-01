# Find a check for a Seattle move

Pick a journey below or run `python3 -B scripts/check-acceptance.py B2223`
from the source folder. You’ll see the exact requirement, a case to try,
the nearby checks and a hands-on exercise. Run the command without an ID
to catch gaps, repeated numbers, outdated section links and missing test files.

The acceptance plan defines the expected
outcomes. Each row here points to a group of related checks. Select the
examples relevant to the particular requirement and follow the
[rehearsal instructions](seattle.md) for the commands and setup. A link
only tells you where to start. It cannot establish full coverage or a pass.

Use invented records and test accounts. Never send the example requests.
For each run, record the commit, device, language, result, evidence and
anything you could not exercise. Keep contact details and household files
out of the report. Retest the failed step and the return to the same move.

## Choose a journey

- [B1–64 · A whole move under pressure](#a-whole-move-under-pressure)
- [B65–123 · Estimates, choices and private records](#estimates-choices-and-private-records)
- [B124–186 · Travel, handoff and the release candidate](#travel-handoff-and-the-release-candidate)
- [B187–260 · Inventory, files and offline access](#inventory-files-and-offline-access)
- [B261–331 · Getting started and checking hours](#getting-started-and-checking-hours)
- [B332–470 · Quote counts and charges](#quote-counts-and-charges)
- [B471–630 · Identity, dates and cartons](#identity-dates-and-cartons)
- [B631–789 · Rooms, deadlines and the truck](#rooms-deadlines-and-the-truck)
- [B790–976 · Camera capture and packing](#camera-capture-and-packing)
- [B977–1168 · Cartons, help, claims and delivery](#cartons-help-claims-and-delivery)
- [B1169–1356 · Company history and unpacking](#company-history-and-unpacking)
- [B1357–1540 · Arrival, mail and urgent help](#arrival-mail-and-urgent-help)
- [B1541–1690 · Pricing, housing and changes at pickup](#pricing-housing-and-changes-at-pickup)
- [B1691–1852 · Measurements, travel and portable copies](#measurements-travel-and-portable-copies)
- [B1853–1950 · Payment, printing and shared files](#payment-printing-and-shared-files)
- [B1951–2080 · Rent, accessibility and comparing offers](#rent-accessibility-and-comparing-offers)
- [B2081–2248 · Home size, long lists and missed pickup](#home-size-long-lists-and-missed-pickup)
- [B2249–2268 · Recovering after a save](#recovering-after-a-save)
- [B2269–2300 · Public help on a phone](#public-help-on-a-phone)
- [B2301–2332 · Washington permit questions](#washington-permit-questions)
- [B2333–2352 · Federal listing dates](#federal-listing-dates)
- [B2353–2388 · Getting ready to speak with an agency](#getting-ready-to-speak-with-an-agency)
- [B2389–2404 · Correcting a delivery account](#correcting-a-delivery-account)
- [B2405–2420 · Open the right issue](#open-the-right-issue)
- [B2421–2452 · Find a report in a long list](#find-a-report-in-a-long-list)
- [B2453–2464 · Help from a phone without a browser](#help-from-a-phone-without-a-browser)
- [B2465–2488 · Return with a delivery problem](#return-with-a-delivery-problem)
- [B2489–2500 · An offer or truck that seems wrong](#an-offer-or-truck-that-seems-wrong)
- [B2501–2508 · A closed collection site](#a-closed-collection-site)
- [B2509–2536 · Review an Apple room scan](#review-an-apple-room-scan)
- [B2537–2544 · Understand the confidence label](#understand-the-confidence-label)
- [B2545–2568 · Read a paper inventory](#read-a-paper-inventory)
- [B2569–2592 · Count in one photo](#count-in-one-photo)
- [B2593–2612 · Review an online recipient](#review-an-online-recipient)
- [B2613–2632 · Recover an interrupted carton scan](#recover-an-interrupted-carton-scan)
- [B2633–2642 · Reject an unreadable photo](#reject-an-unreadable-photo)
- [B2643–2660 · Keep the right picture](#keep-the-right-picture)
- [B2661–2676 · Check the local readers](#check-the-local-readers)
- [B2677–2698 · Count from a picture in the guide](#count-from-a-picture-in-the-guide)
- [B2699–2724 · Review every page](#review-every-page)
- [B2725–2748 · Type from the page](#type-from-the-page)
- [B2749–2768 · Read a photo in the guide](#read-a-photo-in-the-guide)
- [B2769–2796 · Check offer counts from a photo](#check-offer-counts-from-a-photo)
- [B2797–2804 · Judge a scan before using it](#judge-a-scan-before-using-it)
- [B2805–2810 · When the room camera cannot open](#when-the-room-camera-cannot-open)
- [B2811–2824 · Use a camera only while the preview is active](#use-a-camera-only-while-the-preview-is-active)
- [B2825–2836 · See detail in either direction](#see-detail-in-either-direction)
- [B2837–2856 · Test Apple hardware without a move](#test-apple-hardware-without-a-move)
- [B2857–2870 · Hide a private screen in the right window](#hide-a-private-screen-in-the-right-window)
- [B2871–2886 · Keep a local trial separate from release evidence](#keep-a-local-trial-separate-from-release-evidence)
- [B2887–2896 · Resolve conflicting release records](#resolve-conflicting-release-records)
- [B2897–2908 · Read a scan beside a tape measure](#read-a-scan-beside-a-tape-measure)
- [B2909–2920 · Use large print at a workshop](#use-large-print-at-a-workshop)
- [B2921–2932 · Let one tester try a fictional move](#let-one-tester-try-a-fictional-move)
- [B2933–2944 · Record the installed build](#record-the-installed-build)
- [B2945–2956 · Choose one piece in a shared room](#choose-one-piece-in-a-shared-room)
- [B2957–2972 · Read across the quantity column](#read-across-the-quantity-column)
- [B2973–2984 · Check the printed practice pages on a Mac](#check-the-printed-practice-pages-on-a-mac)
- [B2985–2996 · Use the tape at hand](#use-the-tape-at-hand)
- [B2997–3008 · Ask the office what is still open](#ask-the-office-what-is-still-open)
- [B3009–3020 · Match an attachment to a reader](#match-an-attachment-to-a-reader)
- [B3021–3032 · Keep the X in an item name](#keep-the-x-in-an-item-name)
- [B3033–3040 · Review what the phone asks for](#review-what-the-phone-asks-for)
- [B3041–3048 · Keep earlier problems in view](#keep-earlier-problems-in-view)
- [B3049–3060 · Check text copied from a photo](#check-text-copied-from-a-photo)
- [B3061–3064 · Finish a move during review](#finish-a-move-during-review)
- [B3065–3069 · Check three rooms together](#check-three-rooms-together)
- [B3070–3080 · Resume a review from the room list](#resume-a-review-from-the-room-list)
- [B3081–3084 · Open the reviewed camera project](#open-the-reviewed-camera-project)
- [B3085–3091 · Find gaps in a quote](#find-gaps-in-a-quote)
- [B3092–3098 · From a scan to a written quote](#from-a-scan-to-a-written-quote)
- [B3099–3104 · Choose moving items from the computer list](#choose-moving-items-from-the-computer-list)
- [B3105–3112 · Keep an interrupted carton scan out of the record](#keep-an-interrupted-carton-scan-out-of-the-record)
- [B3113–3116 · Try two tags without tapping](#try-two-tags-without-tapping)
- [B3117–3122 · Try the guide without coaching](#try-the-guide-without-coaching)

## A whole move under pressure

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B1–10 Release bars | [Domain · SeattleJourney](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SeattleJourneyTests.swift), [Domain · MoveAgenda](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoveAgendaTests.swift), [Data · SeattleLifecycle](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleLifecycleTests.swift), [Data · SeattleLargeMove](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleLargeMoveTests.swift), [AI · walkthrough-step](../../packages/ai/test/walkthrough-step.test.ts), [Guide · engine](../../kit/test/engine.test.mjs) | Follow an entire move with no model access. Use VoiceOver to identify one next action and find the unresolved loss after closing. |
| B11–17 Follow-through checks | [Data · SeattleOpening](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleOpeningTests.swift), [Data · ShipmentEvidence](../../ios/Packages/HomerData/Tests/HomerDataTests/ShipmentEvidenceTests.swift), [Data · SeattleLifecycle](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleLifecycleTests.swift), [Data · SeattleReservation](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleReservationTests.swift), [Data · SeattleHome](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleHomeTests.swift), [Guide · proof](../../kit/test/proof.test.mjs) | Preserve a demand and actual payments separately. Check a physical carton, inspect the home record and read every attachment in the selected dispute export. |
| B18–23 Second household rehearsal | [Domain · SeattleCompany](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SeattleCompanyTests.swift), [Data · SeattleDateChange](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleDateChangeTests.swift), [Data · SeattleNextMove](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleNextMoveTests.swift), [Guide · handoff](../../kit/test/handoff.test.mjs), [Guide · family](../../kit/test/family.test.mjs) | Ask a second person to repeat the move with the written bid and one corrected date. Check what gets carried to a new home. |
| B24–30 Portable guide and paper rehearsal | [Guide · handoff](../../kit/test/handoff.test.mjs), [Guide · proof](../../kit/test/proof.test.mjs), [Guide · equipment](../../kit/test/equipment.test.mjs), [Guide · copies](../../kit/test/copies.test.mjs), [Data · SeattleGuide](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleGuideTests.swift), [check-seattle.py](../../scripts/check-seattle.py), [check.py](../../kit/paper/check.py), [test_distribute.py](../../kit/test_distribute.py) | Open the blank file at a narrow width, print the intended page and reopen a saved copy on another computer. |
| B31–35 Starting and returning under pressure | [Data · SeattleOpening](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleOpeningTests.swift), [Data · SeattleStartup](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleStartupTests.swift), [Data · HouseholdBootstrapper](../../ios/Packages/HomerData/Tests/HomerDataTests/HouseholdBootstrapperTests.swift), [Data · SyncSession](../../ios/Packages/HomerData/Tests/HomerDataTests/SyncSessionTests.swift), [Guide · setup](../../kit/test/setup.test.mjs) | Try a blocked media directory and first run on a signed phone without iCloud. Confirm public help remains reachable. |
| B36–40 A new payee, a changed bill, or money already sent | [Domain · PaymentHelpSession](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PaymentHelpSessionTests.swift), [Domain · PaymentReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PaymentReviewTests.swift), [Domain · DeliveryBill](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/DeliveryBillTests.swift), [Guide · cautions](../../kit/test/cautions.test.mjs), [Guide · bills](../../kit/test/bills.test.mjs) | Read a payment method, a payment request and a receipt in a narrow view. Recheck contact details with the agencies. |
| B41–47 At the truck with six chairs on one inventory line | [Domain · PieceCount](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PieceCountTests.swift), [Data · CountStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/CountStorageTests.swift), [Data · SeattleLargeMove](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleLargeMoveTests.swift), [Guide · groups](../../kit/test/groups.test.mjs), [Guide · movingday](../../kit/test/movingday.test.mjs) | Count six chairs, transfer a group and correct a discrepancy after reopening the 247-piece move. |
| B48–55 Before the first estimate | [Domain · MoverShortlist](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoverShortlistTests.swift), [Data · SeattleProspect](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleProspectTests.swift), [Domain · CurrentQuote](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CurrentQuoteTests.swift), [Guide · companies](../../kit/test/companies.test.mjs), [Guide · registration](../../kit/test/registration.test.mjs) | Check the current regulator listing and the real carrier separately. Ask a neighbor to repeat the shortlist from a written referral. |
| B56–64 The months after delivery | [Data · SeattleHome](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleHomeTests.swift), [Data · SeattleHomeCopy](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleHomeCopyTests.swift), [Domain · HomeInventory](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HomeInventoryTests.swift), [Guide · home](../../kit/test/home.test.mjs) | Open a closed home after relaunch. Check a room, reminder and a private export with a second reader. |

## Estimates, choices and private records

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B65–74 A quote in Messages or Mail | [Data · SharedQueue](../../ios/Packages/HomerData/Tests/HomerDataTests/SharedQueueTests.swift), [Data · DocumentIntake](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentIntakeTests.swift), [Domain · IncomingMessage](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/IncomingMessageTests.swift), [Domain · MessageBody](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MessageBodyTests.swift), [Guide · daychange](../../kit/test/daychange.test.mjs), [check-share-rule.swift](../../scripts/check-share-rule.swift) | Use the signed extension from Mail and Files. Cancel a partially delivered share and verify it never picks a household. |
| B75 The weekday in the product walkthrough | [Domain · WeekdayChange](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WeekdayChangeTests.swift), [Data · WeekdayPersistence](../../ios/Packages/HomerData/Tests/HomerDataTests/WeekdayPersistenceTests.swift), [Guide · daychange](../../kit/test/daychange.test.mjs) | Choose a weekday across a month boundary on a phone. Reopen and check the date actually kept. |
| B76–84 Comparing the move the household can actually buy | [Domain · CostCalculation](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CostCalculationTests.swift), [Domain · CostOption](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CostOptionTests.swift), [Data · SeattleCost](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCostTests.swift), [Guide · costs](../../kit/test/costs.test.mjs) | Compare the household’s written options with its chosen budget without treating an omitted price as zero. |
| B85–93 A single portable move for a family with different devices | [Data · SeattleCopyReader](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCopyReaderTests.swift), [Data · SeattleCopySession](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCopySessionTests.swift), [Data · SeattleGuide](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleGuideTests.swift), [Guide · locked](../../kit/test/locked.test.mjs), [Guide · handoff](../../kit/test/handoff.test.mjs) | Exchange the protected sample between Safari and an iPhone using Files. Verify the reviewed household and what the preview excludes. |
| B94–98 When a second call contradicts the first | [Data · SeattleProspect](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleProspectTests.swift), [Domain · MoverShortlist](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoverShortlistTests.swift), [Guide · check-history](../../kit/test/check-history.test.mjs), [Guide · companies](../../kit/test/companies.test.mjs) | Have the second caller disagree. Find that contradiction from the shortlist and the new price request. |
| B99–103 Private notes at the loading dock | [Domain · MoveTextPrivacy](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoveTextPrivacyTests.swift), [Domain · ClassERedaction](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ClassERedactionTests.swift), [AI · redact-class-e](../../packages/ai/test/redact-class-e.test.ts), [Guide · privacy](../../kit/test/privacy.test.mjs) | Inspect selected output on a shared computer and the app switcher. Independently review privacy at every export boundary. |
| B104–109 Removing an entire move | [Domain · MoveErasure](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoveErasureTests.swift), [Data · MoveRemoval](../../ios/Packages/HomerData/Tests/HomerDataTests/MoveRemovalTests.swift), [Data · SeattleRemoval](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleRemovalTests.swift) | Delete from one test device. Reconnect a second offline device and confirm unrelated records and files remain. |
| B110 A move with a long history | [Data · CloudRecordScope](../../ios/Packages/HomerData/Tests/HomerDataTests/CloudRecordScopeTests.swift), [Data · SyncSession](../../ios/Packages/HomerData/Tests/HomerDataTests/SyncSessionTests.swift) | Retry a queued cloud operation after another signed device removes the move. Confirm it stays removed. |
| B111–117 Choosing how to move | [Domain · MethodChoice](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MethodChoiceTests.swift), [Data · SeattleMethod](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleMethodTests.swift), [Guide · methods](../../kit/test/methods.test.mjs) | Compare all four methods with someone who has no truck. Ask them to explain which work remains theirs. |
| B118 Carrying a decision to another device | [Data · SeattleDecision](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleDecisionTests.swift), [Data · SeattleMethod](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleMethodTests.swift), [Guide · methods](../../kit/test/methods.test.mjs) | Take a new copy to a different device and check the optional budget and reviewed method only after import. |
| B119–123 Which things are coming? | [Domain · MovingListReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MovingListReviewTests.swift), [Data · SeattleMovingList](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleMovingListTests.swift) | Review a large room by touch. Change a line elsewhere, then confirm the outdated review can’t change the load. |

## Travel, handoff and the release candidate

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B124–129 Getting across town | [Domain · TripPlaces](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TripPlacesTests.swift), [Domain · TripWorksheet](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TripWorksheetTests.swift), [Guide · drive](../../kit/test/drive.test.mjs) | Try two real search results with MapKit on a phone. Change the selection while a route is being calculated. |
| B130–136 A record at handoff | [Domain · ConditionReceipt](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ConditionReceiptTests.swift), [Domain · CustodyTrail](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CustodyTrailTests.swift), [Data · CustodyFile](../../ios/Packages/HomerData/Tests/HomerDataTests/CustodyFileTests.swift), [Data · CustodyStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/CustodyStorageTests.swift) | Capture records on two devices. Confirm which file and version each receipt belongs to after reconnection. |
| B137–143 A closer look at delivery | [PhotoInspectionCheck.swift](../../scripts/PhotoInspectionCheck.swift), [Data · ObservationPhoto](../../ios/Packages/HomerData/Tests/HomerDataTests/ObservationPhotoTests.swift), [Data · CaptureImagePipeline](../../ios/Packages/HomerData/Tests/HomerDataTests/CaptureImagePipelineTests.swift) | Use photographs taken by hand under different lighting. Confirm the user is asked to judge an inspection area and can reject it. |
| B144–147 From a source checkout to a release candidate | [check-ios-resources.py](../../scripts/check-ios-resources.py), [test_ios_resources.py](../../scripts/test_ios_resources.py), [iOS gateway · AppServiceConfiguration](../../ios/Packages/HomerGateway/Tests/HomerGatewayTests/AppServiceConfigurationTests.swift), [Gateway · env](../../services/gateway/test/env.test.ts), [check-seattle.py](../../scripts/check-seattle.py), [check-handoffs.py](../../scripts/check-handoffs.py), [Guide · bundle](../../kit/test/bundle.test.mjs) | Review the signed app, extension, privacy reports and archive contents. Obtain an independent security review before distribution. |
| B148–155 A private move and a change of mind | [Data · OnlineTools](../../ios/Packages/HomerData/Tests/HomerDataTests/OnlineToolsTests.swift), [iOS gateway · OnlinePermission](../../ios/Packages/HomerGateway/Tests/HomerGatewayTests/OnlinePermissionTests.swift), [Domain · DocumentProcessingPolicy](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/DocumentProcessingPolicyTests.swift), [Guide · privacy](../../kit/test/privacy.test.mjs) | Pause requests, resume in another move and check actual network behavior with consent. Inspect iCloud controls on a device. |
| B156–159 A camera that works at the truck and at a table | [Data · CameraOrientation](../../ios/Packages/HomerData/Tests/HomerDataTests/CameraOrientationTests.swift), [Data · CameraSessionState](../../ios/Packages/HomerData/Tests/HomerDataTests/CameraSessionStateTests.swift), [Data · CaptureImagePipeline](../../ios/Packages/HomerData/Tests/HomerDataTests/CaptureImagePipelineTests.swift), [Data · CaptureLifecycle](../../ios/Packages/HomerData/Tests/HomerDataTests/CaptureLifecycleTests.swift) | Rotate iPhone and iPad during capture. Check the orientation of the saved and printed image. |
| B160–168 Before giving a stranger a deposit | [Domain · QuickMover](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuickMoverTests.swift), [Domain · MoverListing](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoverListingTests.swift), [Guide · identity](../../kit/test/identity.test.mjs), [Guide · mover-listing](../../kit/test/mover-listing.test.mjs) | Try a current UTC or FMCSA entry. Verify the office through an independently obtained number before relying on a match. |
| B169–177 When the agreement arrives | [Domain · Agreement](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/AgreementTests.swift), [Data · AgreementSource](../../ios/Packages/HomerData/Tests/HomerDataTests/AgreementSourceTests.swift), [Guide · agreement](../../kit/test/agreement.test.mjs) | Read original and replacement agreements side by side. Confirm differing scope, payment terms and signatures survive a restart. |
| B178–186 The curb outside the building | [Domain · StreetReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/StreetReviewTests.swift), [Data · SeattleStreet](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleStreetTests.swift), [Guide · parking](../../kit/test/parking.test.mjs), [Guide · streets](../../kit/test/streets.test.mjs) | Check today’s street signs, city permit instructions and building hours. Try an out-of-city destination. |

## Inventory, files and offline access

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B187–198 Start with an inventory you already made | [Domain · RoomList](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomListTests.swift), [Data · RoomListFile](../../ios/Packages/HomerData/Tests/HomerDataTests/RoomListFileTests.swift), [Data · RoomListStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/RoomListStorageTests.swift), [Guide · lists](../../kit/test/lists.test.mjs), [Guide · roster](../../kit/test/roster.test.mjs) | Use Files and a real clipboard to bring in a bilingual list. Check duplicates before and after confirmation. |
| B199–210 Before choosing loss protection | [Domain · ProtectionReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ProtectionReviewTests.swift), [Data · SeattleProtection](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleProtectionTests.swift), [Guide · protection](../../kit/test/protection.test.mjs), [protection-vectors.py](../../scripts/protection-vectors.py) | Read actual valuation terms with a licensed professional. Confirm the example never presents a payout or recommendation. |
| B211–215 Current quote and inventory checks | [Domain · CurrentQuote](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CurrentQuoteTests.swift), [Domain · QuoteLimit](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteLimitTests.swift), [Domain · QuoteInventoryMatching](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteInventoryMatchingTests.swift), [Data · QuoteReviewStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/QuoteReviewStorageTests.swift) | Check an older offer on each phone and inspect the draft before approving a new term. |
| B216–228 Files before leaving home | [Data · OfflineReport](../../ios/Packages/HomerData/Tests/HomerDataTests/OfflineReportTests.swift), [Data · OfflineSession](../../ios/Packages/HomerData/Tests/HomerDataTests/OfflineSessionTests.swift), [Data · OriginalPDF](../../ios/Packages/HomerData/Tests/HomerDataTests/OriginalPDFTests.swift), [Data · OriginalRecovery](../../ios/Packages/HomerData/Tests/HomerDataTests/OriginalRecoveryTests.swift) | Turn off connectivity before opening a missing PDF or photo. Test local recovery and an explicitly requested download. |
| B229–234 Keep a bad file off other devices | [Data · UploadCheck](../../ios/Packages/HomerData/Tests/HomerDataTests/UploadCheckTests.swift), [Data · OriginalRace](../../ios/Packages/HomerData/Tests/HomerDataTests/OriginalRaceTests.swift), [Data · OriginalCloudKit](../../ios/Packages/HomerData/Tests/HomerDataTests/OriginalCloudKitTests.swift) | With two test phones, interrupt a media save during sync. Confirm the next upload reads only the reviewed version. |
| B235–240 Bind household sync to the account that was chosen | [Data · AccountSelection](../../ios/Packages/HomerData/Tests/HomerDataTests/AccountSelectionTests.swift), [Data · SyncSession](../../ios/Packages/HomerData/Tests/HomerDataTests/SyncSessionTests.swift), [Data · CloudRecordScope](../../ios/Packages/HomerData/Tests/HomerDataTests/CloudRecordScopeTests.swift) | Switch actual iCloud accounts between a server fetch and the local commit. Inspect the original household after restart. |
| B241–243 Finish the confirmed switch before a restore | [Data · SwitchCleanup](../../ios/Packages/HomerData/Tests/HomerDataTests/SwitchCleanupTests.swift), [Data · HouseholdDiscovery](../../ios/Packages/HomerData/Tests/HomerDataTests/HouseholdDiscoveryTests.swift), [Data · HouseholdBootstrapper](../../ios/Packages/HomerData/Tests/HomerDataTests/HouseholdBootstrapperTests.swift) | Interrupt confirmed account cleanup on a test device. Relaunch at each boundary before restoring the next household. |
| B244–250 Help that works beside the truck | [Domain · TruckGuide](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TruckGuideTests.swift), [Guide · urgent](../../kit/test/urgent.test.mjs), [Guide · bundle](../../kit/test/bundle.test.mjs) | Try both phone menus offline, return focus to the unfinished entry and confirm current agency hours separately. |
| B251–260 A shipment hasn’t arrived | [Domain · ReleaseReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ReleaseReviewTests.swift), [Data · ReleaseStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/ReleaseStorageTests.swift), [Guide · releases](../../kit/test/releases.test.mjs) | Use a narrow phone in both languages. Keep a reported time and the time the user recorded the event distinct. |

## Getting started and checking hours

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B261–270 A useful first minute | [Domain · OpeningAction](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/OpeningActionTests.swift), [Domain · OpeningPlan](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/OpeningPlanTests.swift), [Data · OpeningStore](../../ios/Packages/HomerData/Tests/HomerDataTests/OpeningStoreTests.swift), [Guide · setup](../../kit/test/setup.test.mjs) | Try first launch with no date and an interrupted edit with a large font. Check the next task after relaunch. |
| B271–282 Keep the move through a failed or interrupted download | [Data · SeattleCopyReader](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCopyReaderTests.swift), [Data · SeattleCopySession](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCopySessionTests.swift), [Guide · copies](../../kit/test/copies.test.mjs), [Guide · locked](../../kit/test/locked.test.mjs) | Cancel a download in Files, try the wrong copy, then reopen the intended file in another browser. |
| B283–292 Compare an hourly charge without assuming round-up | [Domain · CrewReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CrewReviewTests.swift), [Domain · WorksheetPrice](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WorksheetPriceTests.swift), [Guide · hourly](../../kit/test/hourly.test.mjs), [Guide · rates](../../kit/test/rates.test.mjs), [hour-vectors.py](../../scripts/hour-vectors.py) | Read the billing method on actual paperwork. Repeat a partial-hour example with a screen reader. |
| B293–305 A record at the truck | [Domain · CrewReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CrewReviewTests.swift), [Domain · CrewSeries](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CrewSeriesTests.swift), [Data · SeattleCrew](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCrewTests.swift), [Guide · clockbook](../../kit/test/clockbook.test.mjs), [Guide · crew](../../kit/test/crew.test.mjs) | Keep two phones offline during a time entry. Resolve both versions after reconnection. Check a repeated hour. |
| B306–318 Ask about a time charge | [Domain · CrewReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CrewReviewTests.swift), [Domain · CrewSeries](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CrewSeriesTests.swift), [Data · SeattleCrew](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCrewTests.swift), [Guide · crew](../../kit/test/crew.test.mjs), [Guide · hourly](../../kit/test/hourly.test.mjs) | Read the request aloud. Confirm which amounts come from records and which are still unknown. |
| B319–323 Take the observed times along | [Data · SeattleCrew](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCrewTests.swift), [Data · SeattleCopyReader](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCopyReaderTests.swift), [Guide · clockbook](../../kit/test/clockbook.test.mjs), [Guide · records](../../kit/test/records.test.mjs) | Open the exported crew log on iPhone. Inspect time zones, revisions and omissions with a second reader. |
| B324–331 Use an hourly rate already entered | [Domain · CrewReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CrewReviewTests.swift), [Data · SeattleCrew](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCrewTests.swift), [Guide · reuse](../../kit/test/reuse.test.mjs), [Guide · hourly](../../kit/test/hourly.test.mjs) | Reuse the earlier rate in the same job. Change the source on another device before saving. |

## Quote counts and charges

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B332–342 Trust the count as well as the noun | [Domain · QuoteInventoryMatching](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteInventoryMatchingTests.swift), [Domain · QuoteSpanVerification](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteSpanVerificationTests.swift), [Guide · countlines](../../kit/test/countlines.test.mjs), [AI · inventory-citation](../../packages/ai/test/inventory-citation.test.ts) | Read counts from a marked-up inventory, with the unit on a separate line. Compare the proposed counts with the visible page. |
| B343–356 Compare the mover’s inventory without retyping it | [Domain · ListedFields](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ListedFieldsTests.swift), [Data · ListedCheckStore](../../ios/Packages/HomerData/Tests/HomerDataTests/ListedCheckStoreTests.swift), [Guide · offerrows](../../kit/test/offerrows.test.mjs), [Guide · listed-fields](../../kit/test/listed-fields.test.mjs) | Try a noisy spreadsheet paste with wrapped names. Confirm the receipt for a group of cartons remains separate. |
| B357–376 Decide which written offer to question first | [Domain · BidPair](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BidPairTests.swift), [Domain · BidFamily](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BidFamilyTests.swift), [Guide · bids](../../kit/test/bids.test.mjs), [Guide · decide](../../kit/test/decide.test.mjs) | Open the less expensive incomplete bid first. Ask a second reader to find the original conflicting call. |
| B377–396 Keep the signs and units on the original quote | [Domain · QuoteNumber](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteNumberTests.swift), [Domain · QuoteCorrection](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteCorrectionTests.swift), [AI · quote-numbers](../../packages/ai/test/quote-numbers.test.ts), [Guide · linecheck](../../kit/test/linecheck.test.mjs) | Zoom in on a printed credit with a minus sign or parentheses. Use assistive technology to correct one amount. |
| B397–408 When two people correct the quote | [Domain · QuoteCorrection](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteCorrectionTests.swift), [Domain · QuoteFigureHistory](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteFigureHistoryTests.swift), [Data · QuoteFigureStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/QuoteFigureStorageTests.swift), [Data · SharedQuoteFigureStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/SharedQuoteFigureStorageTests.swift) | Correct the same quote on two signed phones. Check conflict visibility and history after each reconnects. |
| B409–418 Reading every page that might change the answer | [Domain · QuotePageReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuotePageReviewTests.swift), [Data · QuoteDocumentReview](../../ios/Packages/HomerData/Tests/HomerDataTests/QuoteDocumentReviewTests.swift), [Data · VisibleAgreement](../../ios/Packages/HomerData/Tests/HomerDataTests/VisibleAgreementTests.swift) | Use a multipage scan with an amendment. Verify the supported amount against every rendered page on a device. |
| B419–438 An itemized price check without an account | [Domain · ChargeReader](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ChargeReaderTests.swift), [Domain · ChargeReviewFlow](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ChargeReviewFlowTests.swift), [Domain · ChargeSheet](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ChargeSheetTests.swift), [Guide · itemized](../../kit/test/itemized.test.mjs), [Guide · linecheck](../../kit/test/linecheck.test.mjs) | Review and correct one line on a compact screen. Change languages with a partially edited price. |
| B439–456 When a later line changes the answer | [Data · VisibleAgreement](../../ios/Packages/HomerData/Tests/HomerDataTests/VisibleAgreementTests.swift), [Domain · QuoteNumber](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteNumberTests.swift), [Domain · IncomingMessage](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/IncomingMessageTests.swift), [Domain · QuotePageReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuotePageReviewTests.swift), [Guide · linecheck](../../kit/test/linecheck.test.mjs) | Read a revised price from actual printed and image-only pages. Explain which passages suppressed a suggestion. |
| B457–470 A cited number can still be wrong | [Domain · QuoteNumber](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteNumberTests.swift), [Domain · QuoteSpanVerification](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteSpanVerificationTests.swift), [AI · quote-numbers](../../packages/ai/test/quote-numbers.test.ts), [AI · value-match](../../packages/ai/test/value-match.test.ts), [Evals · extract-quote-eval](../../packages/evals/test/extract-quote-eval.test.ts) | Obtain consent for a live evaluation. Judge missed contradictions separately from the synthetic scoring checks. |

## Identity, dates and cartons

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B471–488 An offer borrows a real business name | [Domain · MoverListing](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoverListingTests.swift), [Domain · QuickMover](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuickMoverTests.swift), [Guide · mover-listing](../../kit/test/mover-listing.test.mjs), [Guide · identity](../../kit/test/identity.test.mjs) | Check a fresh regulator listing with a copied name and mismatching role. Confirm the registration separately. |
| B489–503 Can we shift pickup to Wednesday? | [Domain · WeekdayChange](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WeekdayChangeTests.swift), [Domain · ScheduleMessage](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScheduleMessageTests.swift), [Data · WeekdayPersistence](../../ios/Packages/HomerData/Tests/HomerDataTests/WeekdayPersistenceTests.swift), [Guide · daychange](../../kit/test/daychange.test.mjs) | Choose a Wednesday near a month boundary. Review the building’s original elevator date before accepting. |
| B504–523 Is that day still on the table? | [Domain · ScheduleContext](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScheduleContextTests.swift), [Domain · ScheduleMessage](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScheduleMessageTests.swift), [Domain · IncomingMessage](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/IncomingMessageTests.swift), [Guide · schedulecheck](../../kit/test/schedulecheck.test.mjs) | Share messages from the actual mail client and verify that discarded thread context never revives an old date. |
| B524–539 What does the page show? | [Domain · VisibleSchedule](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/VisibleScheduleTests.swift), [Domain · ScheduleCitation](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScheduleCitationTests.swift), [Data · SchedulePage](../../ios/Packages/HomerData/Tests/HomerDataTests/SchedulePageTests.swift), [Data · VisibleAgreement](../../ios/Packages/HomerData/Tests/HomerDataTests/VisibleAgreementTests.swift) | Try scanned dates, rotated pages and a faint correction on device. Verify the visible schedule before keeping it. |
| B540–559 A date can be on the page and still be wrong | [Domain · ScheduleCitation](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScheduleCitationTests.swift), [Domain · SeattleBookingPrivacy](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SeattleBookingPrivacyTests.swift), [AI · schedule-citation](../../packages/ai/test/schedule-citation.test.ts), [Evals · extract-quote-eval](../../packages/evals/test/extract-quote-eval.test.ts) | Recheck a live proposal on the cited page. Keep model performance separate from deterministic rule behavior. |
| B560–579 Two people check an estimate | [Domain · QuoteScheduleAudit](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteScheduleAuditTests.swift), [Domain · QuoteScheduleEdit](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteScheduleEditTests.swift), [Domain · QuoteScheduleForm](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteScheduleFormTests.swift), [Data · SharedQuoteSchedule](../../ios/Packages/HomerData/Tests/HomerDataTests/SharedQuoteScheduleTests.swift) | Change the same window on two signed devices. Confirm a stale draft cannot settle the discrepancy. |
| B580–599 Find the right box | [Domain · BoxFinder](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxFinderTests.swift), [Data · BoxFinderStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxFinderStorageTests.swift), [Guide · finder](../../kit/test/finder.test.mjs) | Look up the same printed number and a mover sticker in a partially unpacked room. Check focus after opening the box. |
| B600–615 Match the physical carton | [Domain · BoxLabel](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxLabelTests.swift), [Domain · BoxQRCode](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxQRCodeTests.swift), [Data · BoxLabelStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxLabelStorageTests.swift), [check-carton-label.py](../../scripts/check-carton-label.py) | Print at actual size and scan with a real camera. Check a duplicate label and a carton from another move. |
| B616–630 Put an item back on the right list | [Domain · BoxLinkRemoval](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxLinkRemovalTests.swift), [Data · BoxContentsStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxContentsStorageTests.swift), [Guide · unpacking](../../kit/test/unpacking.test.mjs) | Remove one of two similarly named objects. Check its physical label before retrying the packing step. |

## Rooms, deadlines and the truck

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B631–650 Count a room without a camera | [Domain · QuickRoom](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuickRoomTests.swift), [Data · QuickRoomStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/QuickRoomStorageTests.swift), [Guide · pickroom](../../kit/test/pickroom.test.mjs) | Try a room without camera access. Ask a person to correct the count and find what was actually saved. |
| B651–675 Leaving one account and setting up another | [Domain · UtilityReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/UtilityReviewTests.swift), [Data · SeattleUtilityStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleUtilityStorageTests.swift), [Guide · services](../../kit/test/services.test.mjs), [Guide · utilitydays](../../kit/test/utilitydays.test.mjs) | Review each utility with the provider in both cities. Check old and new service dates from the actual records. |
| B676–698 Four days to move | [Domain · MoveAgenda](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoveAgendaTests.swift), [Domain · OpeningPlan](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/OpeningPlanTests.swift), [Data · OpeningStore](../../ios/Packages/HomerData/Tests/HomerDataTests/OpeningStoreTests.swift), [Guide · agenda](../../kit/test/agenda.test.mjs), [Guide · opening-days](../../kit/test/opening-days.test.mjs) | Follow the first morning with only four days left. Return after midnight and find the next unfinished task. |
| B699–718 Plan first, and confirm a single day | [Domain · CalendarRanges](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CalendarRangesTests.swift), [Domain · MoveAgenda](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoveAgendaTests.swift), [Data · SeattlePhoneReminder](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattlePhoneReminderTests.swift), [Guide · calendar](../../kit/test/calendar.test.mjs), [check-calendar.py](../../scripts/check-calendar.py) | Import a reminder into Calendar. Check the date at the destination and what happens after a schedule change. |
| B719–737 Calendar windows a household can rely on | [Domain · CalendarRanges](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CalendarRangesTests.swift), [Contracts · CalendarDate](../../ios/Packages/HomerContracts/Tests/HomerContractsTests/CalendarDateTests.swift), [Guide · calendar](../../kit/test/calendar.test.mjs), [check-calendar.py](../../scripts/check-calendar.py) | Open a calendar on devices in two different time zones, including a daylight saving transition. |
| B738–762 Check who arrived | [Domain · TruckCheck](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TruckCheckTests.swift), [Data · TruckNote](../../ios/Packages/HomerData/Tests/HomerDataTests/TruckNoteTests.swift), [Guide · truckcheck](../../kit/test/truckcheck.test.mjs) | With an unfamiliar crew at the door, compare the physical paperwork and truck while protecting the draft underneath. |
| B763–789 Walk through a rental | [Domain · RentalAdvice](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RentalAdviceTests.swift), [Domain · RentalReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RentalReviewTests.swift), [Domain · RentalSession](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RentalSessionTests.swift), [Data · RentalStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/RentalStorageTests.swift), [Guide · rental](../../kit/test/rental.test.mjs) | Walk one real room in both languages. Check which descriptions and photos reach a printed copy. |

## Camera capture and packing

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B790–816 From a camera to an honest inventory | [Domain · GuidedInventory](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/GuidedInventoryTests.swift), [Data · GuidedSave](../../ios/Packages/HomerData/Tests/HomerDataTests/GuidedSaveTests.swift), [Data · LiveRoom](../../ios/Packages/HomerData/Tests/HomerDataTests/LiveRoomTests.swift), [AI · walkthrough-step](../../packages/ai/test/walkthrough-step.test.ts), [Gateway · app-walkthrough](../../services/gateway/test/app-walkthrough.test.ts) | On a phone, cover the camera, pause, dismiss a suggestion and resume. Check any proposed counts against the actual room. |
| B817–846 When the camera and the conversation move at different speeds | [Domain · WalkthroughSessionEngine](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WalkthroughSessionEngineTests.swift), [Domain · WalkthroughStepCadence](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WalkthroughStepCadenceTests.swift), [Data · WalkthroughKeyframeBuffer](../../ios/Packages/HomerData/Tests/HomerDataTests/WalkthroughKeyframeBufferTests.swift), [Data · WalkthroughKeyframeDecision](../../ios/Packages/HomerData/Tests/HomerDataTests/WalkthroughKeyframeDecisionTests.swift), [Evals · walkthrough-corpus](../../packages/evals/test/walkthrough-corpus.test.ts) | Walk slowly then quickly between rooms. Check that a delayed reply still appears beside the correct view. |
| B847–849 A phone left on the same scene | [Domain · WalkthroughStepCadence](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WalkthroughStepCadenceTests.swift), [Data · LiveRoom](../../ios/Packages/HomerData/Tests/HomerDataTests/LiveRoomTests.swift), [Data · WalkthroughKeyframeDecision](../../ios/Packages/HomerData/Tests/HomerDataTests/WalkthroughKeyframeDecisionTests.swift) | Hold the phone steady long enough to observe a single useful pause. Repeat on an older device. |
| B850–854 Keep recognition history proportional to what I save | [Data · GuidedSave](../../ios/Packages/HomerData/Tests/HomerDataTests/GuidedSaveTests.swift), [Data · LiveRoom](../../ios/Packages/HomerData/Tests/HomerDataTests/LiveRoomTests.swift), [Domain · WalkthroughSessionEngine](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WalkthroughSessionEngineTests.swift) | Cancel a room with no kept suggestions. Inspect the on-device media and history after relaunch. |
| B855–886 Packing a partly filled box | [Domain · CartonDecision](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CartonDecisionTests.swift), [Data · CartonRun](../../ios/Packages/HomerData/Tests/HomerDataTests/CartonRunTests.swift), [Data · CartonStore](../../ios/Packages/HomerData/Tests/HomerDataTests/CartonStoreTests.swift), [AI · box-contents-step](../../packages/ai/test/box-contents-step.test.ts), [Gateway · app-box-contents](../../services/gateway/test/app-box-contents.test.ts) | Try a real partly filled carton offline. Check the selected view, item list and warning before closing it. |
| B887–916 Empty a home before the truck comes | [Domain · HouseholdCleanout](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HouseholdCleanoutTests.swift), [Guide · cleanout](../../kit/test/cleanout.test.mjs), [check-seattle.py](../../scripts/check-seattle.py) | Verify receiving locations, accepted items and hours with providers. Print the current selection on a public computer. |
| B917–946 Check what belongs in a box | [Domain · PackingReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PackingReviewTests.swift), [Domain · PackingSelection](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PackingSelectionTests.swift), [Guide · packcheck](../../kit/test/packcheck.test.mjs), [AI · packing-review](../../packages/ai/test/packing-review.test.ts) | Review real labels with the carrier or local disposal program. Check small hazards and ambiguous items separately. |
| B947–976 A crew can use this copy | [Domain · CrewHandout](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CrewHandoutTests.swift), [Data · CrewHandoutPDF](../../ios/Packages/HomerData/Tests/HomerDataTests/CrewHandoutPDFTests.swift), [Data · BriefingStore](../../ios/Packages/HomerData/Tests/HomerDataTests/BriefingStoreTests.swift), [Guide · handout](../../kit/test/handout.test.mjs) | Print the helper copy. Ask another person to locate one carton without seeing private notes or payment details. |

## Cartons, help, claims and delivery

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B977–984 Removing the right carton | [Data · BoxRemoval](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxRemovalTests.swift), [Domain · BoxCommands](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxCommandsTests.swift), [Data · BoxLifecycle](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxLifecycleTests.swift) | Try two cartons with the same number. Verify the chosen carton, room, contents and history before removal. |
| B985–1020 Ask for packing help without giving away the move | [Domain · PackingRequest](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PackingRequestTests.swift), [Domain · PackingSelection](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PackingSelectionTests.swift), [Data · PackingGuidanceImagePrep](../../ios/Packages/HomerData/Tests/HomerDataTests/PackingGuidanceImagePrepTests.swift), [AI · packing-guidance](../../packages/ai/test/packing-guidance.test.ts), [Gateway · app-packing-guidance](../../services/gateway/test/app-packing-guidance.test.ts) | Try real photos, network interruption and manual packing. Recheck every suggested pairing against physical constraints. |
| B1021–1060 A written claim for more than one loss | [Domain · LossLetter](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/LossLetterTests.swift), [Domain · LossReport](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/LossReportTests.swift), [Data · SeattleClaimReview](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleClaimReviewTests.swift), [Guide · claims](../../kit/test/claims.test.mjs) | Review the two-loss draft with original records. Check the export for optional values and files. Nothing should be submitted. |
| B1061–1104 When the bill names a new weight | [Domain · WeightSession](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WeightSessionTests.swift), [Data · WeightSource](../../ios/Packages/HomerData/Tests/HomerDataTests/WeightSourceTests.swift), [Data · WeightStore](../../ios/Packages/HomerData/Tests/HomerDataTests/WeightStoreTests.swift), [Guide · weight](../../kit/test/weight.test.mjs), [Guide · weightflow](../../kit/test/weightflow.test.mjs) | Use actual weight tickets. Check that the questions fit this trip and a still-available opportunity to ask. |
| B1105–1140 Getting to work while the truck waits | [Domain · TruckStageReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TruckStageReviewTests.swift), [Data · TruckStageStore](../../ios/Packages/HomerData/Tests/HomerDataTests/TruckStageStoreTests.swift), [Data · SeattleLargeMove](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleLargeMoveTests.swift), [Guide · movingday](../../kit/test/movingday.test.mjs) | Count a real group with a helper. Interrupt the stage review and try to act on the earlier count. |
| B1141–1168 Keep a condition report through sync and interruption | [Domain · ConditionReceipt](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ConditionReceiptTests.swift), [Data · SeattleCondition](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleConditionTests.swift), [Data · ObservationPhoto](../../ios/Packages/HomerData/Tests/HomerDataTests/ObservationPhotoTests.swift), [Data · InspectionStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/InspectionStorageTests.swift) | Take a condition photo, lock the device and sync a correction. Check that the right report survives. |

## Company history and unpacking

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B1169–1190 Find the disputed check at the truck | [Domain · BidPair](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BidPairTests.swift), [Data · SeattleProspect](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleProspectTests.swift), [Guide · check-history](../../kit/test/check-history.test.mjs), [Guide · handoff](../../kit/test/handoff.test.mjs) | On a phone at the truck, return to the disputed call from the current stage. Identify the correct company. |
| B1191–1216 A registration for the company that will take custody | [Domain · Registration](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RegistrationTests.swift), [Domain · SeattleCompany](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SeattleCompanyTests.swift), [Guide · registration](../../kit/test/registration.test.mjs), [Guide · identity](../../kit/test/identity.test.mjs) | Check the current registry for the company taking custody. Confirm exactly what the registration says it can do. |
| B1217–1238 Where did my deposit go? | [Domain · BidFamily](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BidFamilyTests.swift), [Domain · BidPrice](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BidPriceTests.swift), [Data · EarlierPrice](../../ios/Packages/HomerData/Tests/HomerDataTests/EarlierPriceTests.swift), [Guide · receipt-links](../../kit/test/receipt-links.test.mjs) | Compare the original receipt and two later revisions. Recheck a changed public number before treating the deposit as credited. |
| B1239–1264 Get back to the right offer | [Domain · OfferIndex](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/OfferIndexTests.swift), [Data · OfferListStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/OfferListStorageTests.swift), [Guide · offer-desk](../../kit/test/offer-desk.test.mjs) | With many offers, locate the revised version with a hardware keyboard and return to the same place after reading it. |
| B1265–1296 Reuse an independently found directory entry | [Domain · MoverListing](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoverListingTests.swift), [Domain · QuickMover](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuickMoverTests.swift), [Guide · mover-listing](../../kit/test/mover-listing.test.mjs), [Guide · identity](../../kit/test/identity.test.mjs) | Paste a current public listing. Check the preview, a missing detail and a deliberate role mismatch. |
| B1297–1320 Trust the count inside a carton | [Domain · BoxInspection](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxInspectionTests.swift), [Domain · BoxManifest](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxManifestTests.swift), [Data · BoxInspectionStore](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxInspectionStoreTests.swift), [Guide · unpacking](../../kit/test/unpacking.test.mjs) | Open a real carton and account for each line separately. Add a correction on a second phone before saving. |
| B1321–1356 Find the kettle while the rooms are still in boxes | [Domain · BoxFinder](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxFinderTests.swift), [Domain · HomeInventory](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HomeInventoryTests.swift), [Data · UnpackingStore](../../ios/Packages/HomerData/Tests/HomerDataTests/UnpackingStoreTests.swift), [Guide · finder](../../kit/test/finder.test.mjs), [Guide · unpacking](../../kit/test/unpacking.test.mjs) | Find an unpacked kettle from both the original and new room. Reopen after correcting a count. |

## Arrival, mail and urgent help

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B1357–1404 A camera that didn’t go on the truck | [Domain · SeparateArrival](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SeparateArrivalTests.swift), [Data · SeparateArrivalStore](../../ios/Packages/HomerData/Tests/HomerDataTests/SeparateArrivalStoreTests.swift), [Guide · separate](../../kit/test/separate.test.mjs), [Guide · off-load](../../kit/test/off-load.test.mjs), [Contracts · SeparateFixture](../../ios/Packages/HomerContracts/Tests/HomerContractsTests/SeparateFixtureTests.swift) | Check one set-aside item at the new home. Repeat with an older conflicting report and review the available history. |
| B1405–1440 The last look and the first night | [Domain · Overnight](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/OvernightTests.swift), [Data · OvernightStore](../../ios/Packages/HomerData/Tests/HomerDataTests/OvernightStoreTests.swift), [Guide · overnight](../../kit/test/overnight.test.mjs), [Guide · overnight-reminder](../../kit/test/overnight-reminder.test.mjs) | Repeat the last look with limited connectivity. Check daylight, pickup dates and what appears in a reminder. |
| B1441–1484 A change of address without an address book | [Domain · MailReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MailReviewTests.swift), [Domain · PostalEntry](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PostalEntryTests.swift), [Data · MailStore](../../ios/Packages/HomerData/Tests/HomerDataTests/MailStoreTests.swift), [Guide · mail](../../kit/test/mail.test.mjs), [Guide · mail-copy](../../kit/test/mail-copy.test.mjs) | Review the actual postal and agency instructions for the household. Inspect a shared reminder for addresses and names. |
| B1485–1496 One mail review in a shared household | [Domain · MailShared](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MailSharedTests.swift), [Data · MailStore](../../ios/Packages/HomerData/Tests/HomerDataTests/MailStoreTests.swift), [Contracts · MailFixture](../../ios/Packages/HomerContracts/Tests/HomerContractsTests/MailFixtureTests.swift), [Guide · mail-reminder](../../kit/test/mail-reminder.test.mjs) | Make different changes on two signed phones offline. Verify they do not combine into an imagined completion. |
| B1497–1540 Find help in the words a resident uses | [Domain · HelpSearch](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HelpSearchTests.swift), [Guide · help-search](../../kit/test/help-search.test.mjs), [Guide · bundle](../../kit/test/bundle.test.mjs) | Give a first-time reader a moving question in their language. Observe discovery, return focus and clearing on exit. |

## Pricing, housing and changes at pickup

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B1541–1576 Check a written price before opening a move | [Domain · ChargeReader](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ChargeReaderTests.swift), [Domain · ChargeReviewFlow](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ChargeReviewFlowTests.swift), [Domain · ChargeSheet](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ChargeSheetTests.swift), [Guide · charge-review](../../kit/test/charge-review.test.mjs), [Guide · itemized](../../kit/test/itemized.test.mjs) | Review a complex written price on a narrow screen. Check what is included and what was left unresolved. |
| B1577–1600 When the next line changes the price | [Domain · ChargeReader](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ChargeReaderTests.swift), [Domain · ChargeSheet](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ChargeSheetTests.swift), [Guide · charge-review](../../kit/test/charge-review.test.mjs), [Guide · linecheck](../../kit/test/linecheck.test.mjs) | Try a newly worded credit or upper limit on a real document and confirm the reader can question the amount. |
| B1601–1606 A question from the truck | [Domain · HelpSearch](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HelpSearchTests.swift), [Domain · TruckGuide](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TruckGuideTests.swift), [Guide · help-search](../../kit/test/help-search.test.mjs), [Guide · urgent](../../kit/test/urgent.test.mjs) | Try a threat and a routine street number offline. Check the safety instruction without placing a call. |
| B1607–1646 When a renter may have to move | [Domain · HousingGuide](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HousingGuideTests.swift), [Guide · housing](../../kit/test/housing.test.mjs), [Guide · bundle](../../kit/test/bundle.test.mjs), [check_housing.py](../../kit/paper/check_housing.py) | Recheck local intake, published hours and languages. Print both languages. A directory entry cannot establish eligibility. |
| B1647–1654 When the paper or the lock has changed | [Domain · HousingGuide](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HousingGuideTests.swift), [Domain · HelpSearch](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HelpSearchTests.swift), [Guide · housing](../../kit/test/housing.test.mjs), [Guide · help-search](../../kit/test/help-search.test.mjs) | Use an unfamiliar example notice with an advocate. Separate court, lockout and general housing routes. |
| B1655–1690 When a mover changes the price at pickup | [Domain · PriceChange](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PriceChangeTests.swift), [Domain · TruckGuide](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TruckGuideTests.swift), [Guide · repricing](../../kit/test/repricing.test.mjs), [Guide · urgent](../../kit/test/urgent.test.mjs) | Read the original and proposed change beside a partly loaded truck. Check both languages and the return to the draft. |

## Measurements, travel and portable copies

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B1691–1714 When a scan shows a sofa and a weight | [Domain · RoomPlanMeasuredCandidate](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomPlanMeasuredCandidateTests.swift), [Domain · RoomPlanSummaryMapper](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomPlanSummaryMapperTests.swift), [Domain · InventoryEstimate](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/InventoryEstimateTests.swift), [Data · HomeSizeAndDispositionLifecycle](../../ios/Packages/HomerData/Tests/HomerDataTests/HomeSizeAndDispositionLifecycleTests.swift), [Data · RoomPlanOutboundShape](../../ios/Packages/HomerData/Tests/HomerDataTests/RoomPlanOutboundShapeTests.swift) | Scan a sofa with LiDAR, then correct the room. Ask a second reader to distinguish a measured dimension from the estimated weight. |
| B1715–1756 What changed between two shipment figures | [Domain · StatedFigure](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/StatedFigureTests.swift), [Data · ShipmentEvidence](../../ios/Packages/HomerData/Tests/HomerDataTests/ShipmentEvidenceTests.swift), [Guide · shipment-figures](../../kit/test/shipment-figures.test.mjs) | Read two actual labels with different units. Check a partial shipment and a missing weight on both devices before discussing a difference. |
| B1757–1786 Can I get the truck back and check the rate? | [Domain · TripWorksheet](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TripWorksheetTests.swift), [Domain · WorksheetPrice](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/WorksheetPriceTests.swift), [Guide · drive](../../kit/test/drive.test.mjs), [Guide · worksheet](../../kit/test/worksheet.test.mjs), [Guide · rates](../../kit/test/rates.test.mjs) | Test a real return deadline when the trip crosses midnight. Compare the result with a handwritten timeline and the rental terms. |
| B1787–1818 Can I keep my work and leave this computer? | [Data · SeattleCopySession](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCopySessionTests.swift), [Guide · copies](../../kit/test/copies.test.mjs), [Guide · file-choices](../../kit/test/file-choices.test.mjs), [Guide · locked](../../kit/test/locked.test.mjs) | With invented data, cancel Save on a shared computer, try again, reopen elsewhere and check what is left on disk and in the browser. |
| B1819–1852 Take the room list from a phone to a computer | [Domain · PhoneList](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PhoneListTests.swift), [Data · PhoneListStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/PhoneListStorageTests.swift), [Guide · phone-list](../../kit/test/phone-list.test.mjs), [check-handoffs.py](../../scripts/check-handoffs.py) | Transfer a room list through Files on a phone and a desktop. Inspect the outgoing file first, then verify linked cartons and duplicates. |

## Payment, printing and shared files

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B1853–1884 Payment pressure and recovery in Spanish and English | [Domain · PaymentHelpSession](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PaymentHelpSessionTests.swift), [Domain · PaymentReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PaymentReviewTests.swift), [Guide · cautions](../../kit/test/cautions.test.mjs), [Guide · bundle](../../kit/test/bundle.test.mjs) | In both languages, follow a changed payment request and money already sent. Check the contact path without calling or transmitting anything. |
| B1885–1900 Print just the intended page | [Guide · printing](../../kit/test/printing.test.mjs), [Guide · bundle](../../kit/test/bundle.test.mjs) | Print with the browser shortcut and the page control in Safari and Chrome. Check the preview for hidden records, blank pages and clipped text. |
| B1901–1924 A shared quote must wait for the right move | [Domain · SharedDestination](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SharedDestinationTests.swift), [Data · DocumentInbox](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentInboxTests.swift), [Data · DocumentIntake](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentIntakeTests.swift), [Data · DocumentImportReview](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentImportReviewTests.swift) | Share an estimate from Mail before opening the app. Switch households during review and confirm the right file goes to the intended move only. |
| B1925–1944 A kept PDF must open | [Data · DocumentImportReview](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentImportReviewTests.swift), [Data · DocumentIntake](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentIntakeTests.swift), [Data · OriginalPDF](../../ios/Packages/HomerData/Tests/HomerDataTests/OriginalPDFTests.swift), [Data · DocumentTextExtractor](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentTextExtractorTests.swift) | Try a real text PDF and an image-only page from Files. Interrupt the import, reopen offline and inspect the original at full size. |
| B1945–1950 A failed file must not bury a warning about a mover | [Domain · AttentionCardBuilder](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/AttentionCardBuilderTests.swift), [Domain · DocumentQuarantineCardBuilder](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/DocumentQuarantineCardBuilderTests.swift), [Data · DocumentNavigation](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentNavigationTests.swift) | Make several files fail together. Confirm that a changed carrier is still visible at the top and every file is reachable with VoiceOver. |

## Rent, accessibility and comparing offers

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B1951–1986 What happened to the rental deposit? | [Domain · DepositReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/DepositReviewTests.swift), [Domain · DepositSession](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/DepositSessionTests.swift), [Guide · deposit](../../kit/test/deposit.test.mjs) | Compare a dated sample statement and receipts in both languages. Verify current local rules and contact links before handing out a printed draft. |
| B1987–2006 Can I read and correct these fields? | [check-guide-controls.py](../../scripts/check-guide-controls.py), [Guide · guide-controls](../../kit/test/guide-controls.test.mjs), [Guide · deposit](../../kit/test/deposit.test.mjs) | Test at 320 points and 200% zoom. Use the keyboard and a screen reader to fix errors and hear the purpose of repeated fields. |
| B2007–2032 Forty offers on the same move | [Guide · history-flow](../../kit/test/history-flow.test.mjs), [Guide · long-offers](../../kit/test/long-offers.test.mjs), [Guide · offer-desk](../../kit/test/offer-desk.test.mjs) | Use 40 offers in a narrow window. Return from a comparison, revise an older offer and check focus and the chosen agreement after reopening. |
| B2033–2080 Three prices for the same move? | [Domain · BidTrio](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BidTrioTests.swift), [Data · OfferChoice](../../ios/Packages/HomerData/Tests/HomerDataTests/OfferChoiceTests.swift), [Guide · three-flow](../../kit/test/three-flow.test.mjs), [Guide · three](../../kit/test/three.test.mjs) | Ask a resident to compare three differently scoped estimates, explain what the prices leave out and return to the original version on each device. |

## Home size, long lists and missed pickup

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2081–2128 Will this smaller load help? | [Domain · SpaceRange](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SpaceRangeTests.swift), [Domain · SpaceReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SpaceReviewTests.swift), [Data · SpaceStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/SpaceStorageTests.swift), [Guide · space-flow](../../kit/test/space-flow.test.mjs), [Guide · space](../../kit/test/space.test.mjs) | Try a smaller home with a few unresolved items. Check that a trial leaves the saved plan intact, then confirm one choice and reopen both views. |
| B2129–2152 Which home am I sizing? | [Domain · HomeSizeBand](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HomeSizeBandTests.swift), [Domain · HomeSizeEdit](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HomeSizeEditTests.swift), [Data · HomeSizeTicket](../../ios/Packages/HomerData/Tests/HomerDataTests/HomeSizeTicketTests.swift) | Change the bedroom count at one end while a second phone edits the other. Verify both addresses and the size the comparison actually uses. |
| B2153–2196 Find the right line as the list changes | [Guide · piece-flow](../../kit/test/piece-flow.test.mjs), [Guide · piece-guards](../../kit/test/piece-guards.test.mjs), [Guide · piece-pages](../../kit/test/piece-pages.test.mjs) | With a screen reader, find the 173rd line and change a filter while partway through a page. Check that count, focus and printed list still agree. |
| B2197–2248 My movers haven’t arrived | [Domain · PickupReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PickupReviewTests.swift), [Domain · HelpSearch](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HelpSearchTests.swift), [Domain · TruckGuide](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TruckGuideTests.swift), [Guide · pickup-flow](../../kit/test/pickup-flow.test.mjs), [Guide · pickup](../../kit/test/pickup.test.mjs), [Guide · help-search](../../kit/test/help-search.test.mjs), [check-guide-controls.py](../../scripts/check-guide-controls.py) | In English and Spanish, rehearse a late truck with 90 minutes of access and a partial pickup. Lose connectivity and check the draft and custody warning. |

## Recovering after a save

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2249–2268 Did my payment save? | [Domain · MoveSaveStatus](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoveSaveStatusTests.swift), [Data · SavedMove](../../ios/Packages/HomerData/Tests/HomerDataTests/SavedMoveTests.swift), [Domain · RentalSession](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RentalSessionTests.swift), [Data · RentalStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/RentalStorageTests.swift), [Data · TruckNote](../../ios/Packages/HomerData/Tests/HomerDataTests/TruckNoteTests.swift), [Data · SeattleCrew](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCrewTests.swift), [Data · ShipmentEvidence](../../ios/Packages/HomerData/Tests/HomerDataTests/ShipmentEvidenceTests.swift) | Interrupt the display read after recording a payment. Reload twice, reopen the ledger and compare it with the receipt before entering a separate payment. |

## Public help on a phone

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2269–2300 Moving day on a phone without the app | [Guide · phone-guide](../../kit/test/phone-guide.test.mjs), [check_pocket.py](../../kit/paper/check_pocket.py), [Guide · urgent](../../kit/test/urgent.test.mjs), [test_distribute.py](../../kit/test_distribute.py), [check-ios-resources.py](../../scripts/check-ios-resources.py), [check-seattle.py](../../scripts/check-seattle.py) | Save the public PDF from each client. Open it in airplane mode, find a question in Spanish, switch to English and return using only page numbers. |

## Washington permit questions

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2301–2332 Two permits on one Washington page | [Guide · permit-rows](../../kit/test/permit-rows.test.mjs), [Domain · PermitReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PermitReviewTests.swift), [Guide · mover-listing](../../kit/test/mover-listing.test.mjs), [Guide · listed-fields](../../kit/test/listed-fields.test.mjs), [Guide · bundle](../../kit/test/bundle.test.mjs), [Domain · SeattleCompany](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SeattleCompanyTests.swift), [Domain · MoverListing](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoverListingTests.swift), [Domain · ListedFields](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ListedFieldsTests.swift) | Read a mixed 207 table aloud. Change the written prefix and check the distinct statuses. Ask the resident what still needs confirming before paying. |

## Federal listing dates

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2333–2352 Date on a copied federal record | [Guide · agency-date](../../kit/test/agency-date.test.mjs), [Domain · ListingDataDate](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ListingDataDateTests.swift), [Guide · mover-listing](../../kit/test/mover-listing.test.mjs), [Domain · MoverListing](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MoverListingTests.swift), [Guide · listed-fields](../../kit/test/listed-fields.test.mjs), [Domain · ListedFields](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ListedFieldsTests.swift), [Guide · bundle](../../kit/test/bundle.test.mjs), [Domain · SeattleCompany](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SeattleCompanyTests.swift) | Paste a US date in the Spanish worksheet. Ask which month is shown, when the office was checked and what a caller still needs to establish. |

## Getting ready to speak with an agency

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2353–2388 What to say when the agency answers | [Guide · agency-call](../../kit/test/agency-call.test.mjs), [Guide · agency-flow](../../kit/test/agency-flow.test.mjs), [Domain · AgencyCall](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/AgencyCallTests.swift), [Domain · ReleaseReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ReleaseReviewTests.swift), [Domain · TruckGuide](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/TruckGuideTests.swift), [Guide · releases](../../kit/test/releases.test.mjs), [Guide · urgent](../../kit/test/urgent.test.mjs), [Data · ReleaseStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/ReleaseStorageTests.swift) | Use a late shipment with no demand and a separate refusal followed by a correction. Switch languages, check a document, hide the numbers and reopen the report. |

## Correcting a delivery account

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2389–2404 Which account am I reading? | [Domain · ReleaseReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ReleaseReviewTests.swift), [Guide · releases](../../kit/test/releases.test.mjs), [Domain · AgencyCall](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/AgencyCallTests.swift), [Guide · agency-call](../../kit/test/agency-call.test.mjs), [Guide · agency-flow](../../kit/test/agency-flow.test.mjs), [Data · ReleaseStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/ReleaseStorageTests.swift) | Correct a reported refusal and add a routine call. Reopen from the home screen and review the correction in both clients without treating the original allegation as current. |

## Open the right issue

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2405–2420 Open the report the reminder was about | [Domain · ReleaseReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ReleaseReviewTests.swift), [Guide · agency-flow](../../kit/test/agency-flow.test.mjs), [Guide · releases](../../kit/test/releases.test.mjs), [Domain · AgencyCall](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/AgencyCallTests.swift), [Guide · agency-call](../../kit/test/agency-call.test.mjs) | Open an older reminder with two similar reports. Add a follow-up, close and reopen it, then remove it. Check that no other report silently takes its place. |

## Find a report in a long list

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2421–2452 Find a report in a long list | [Domain · IncidentDirectory](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/IncidentDirectoryTests.swift), [Guide · issue-directory](../../kit/test/issue-directory.test.mjs), [Guide · bundle](../../kit/test/bundle.test.mjs), [Domain · ReleaseReview](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ReleaseReviewTests.swift), [Guide · agency-flow](../../kit/test/agency-flow.test.mjs), [Guide · releases](../../kit/test/releases.test.mjs), [Guide · agency-call](../../kit/test/agency-call.test.mjs), [Guide · guide-controls](../../kit/test/guide-controls.test.mjs) | Open Report 72 on a shared screen. Find the first correction in a long history and return to a previously filtered page without opening an unrelated report. |

## Help from a phone without a browser

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2453–2464 Help in the first text file | [Guide · start-file](../../kit/test/start-file.test.mjs), [test_distribute.py](../../kit/test_distribute.py), [Guide · urgent](../../kit/test/urgent.test.mjs), [Guide · phone-guide](../../kit/test/phone-guide.test.mjs), [check-seattle.py](../../scripts/check-seattle.py) | Unzip the kit on a phone without data service. Read the start sheet and open both handouts in Spanish without using HTML. Find both lines in either language. With only the text, check the deposit, payment and login code instructions. Find the worksheet before opening a browser. |

## Return with a delivery problem

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2465–2480 Bring the delivery record back to the phone | [Data · DeliveryReturn](../../ios/Packages/HomerData/Tests/HomerDataTests/DeliveryReturnTests.swift), [Guide · delivery-journey](../../kit/test/delivery-journey.test.mjs), [check-handoffs.py](../../scripts/check-handoffs.py), [Data · PhoneListStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/PhoneListStorageTests.swift), [Data · ReleaseStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/ReleaseStorageTests.swift), [Data · SeattleCopyReader](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleCopyReaderTests.swift), [Guide · bundle](../../kit/test/bundle.test.mjs), [Guide · issue-directory](../../kit/test/issue-directory.test.mjs) | Start with the protected phone list. Use matching price requests, then correct one delivery report. Save, reopen and bring the second file into an unrelated household without changing the earlier move. |
| B2481–2488 Read the history of equal requests | [Guide · request-history](../../kit/test/request-history.test.mjs), [Domain · SeattleJourney](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SeattleJourneyTests.swift), [Data · DeliveryReturn](../../ios/Packages/HomerData/Tests/HomerDataTests/DeliveryReturnTests.swift), [Guide · delivery-journey](../../kit/test/delivery-journey.test.mjs), [check-handoffs.py](../../scripts/check-handoffs.py), [test_handoffs.py](../../scripts/test_handoffs.py) | Record two identical requests with a payment between them. Resolve the first. Compare the totals with the requests in the ledger and on the phone. Check a printout with status, then one without. |

## An offer or truck that seems wrong

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2489–2500 When an offer looks wrong | [Guide · help-search](../../kit/test/help-search.test.mjs), [Domain · HelpSearch](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HelpSearchTests.swift), [Guide · identity](../../kit/test/identity.test.mjs), [Domain · QuickMover](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuickMoverTests.swift), [Guide · bundle](../../kit/test/bundle.test.mjs) | Compare a rental truck you booked with one that just arrived. Check a quote given sight unseen. Even if every number matches, find the questions about the office, paperwork and payment before agreeing. |

## A closed collection site

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2501–2508 When the old drop-off listing still appears | [Guide · notice](../../kit/test/notice.test.mjs) | Choose a language. Show which site closed and what you would confirm before driving. Read the phone hours separately. Repeat from the text file with no service. Do not call during a rehearsal. |

## Review an Apple room scan

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2509–2536 Scan a room before adding anything | [Domain · RoomSurvey](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomSurveyTests.swift), [Data · RoomSurveySave](../../ios/Packages/HomerData/Tests/HomerDataTests/RoomSurveySaveTests.swift) | Follow the [hardware run](room-scan.md). Interrupt one scan. In airplane mode, keep one of two matching chairs and leave the landlord’s fridge. Check the saved measurements, then confirm and rescan. |

## Understand the confidence label

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2537–2544 Reading scan quality | [Domain · RoomSurvey](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomSurveyTests.swift), [Domain · InventoryEstimate](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/InventoryEstimateTests.swift), [Domain · RoomPlanMeasuredCandidate](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomPlanMeasuredCandidateTests.swift), [Data · WeightSource](../../ios/Packages/HomerData/Tests/HomerDataTests/WeightSourceTests.swift) | Check a sofa in a room, a review, the moving list, space planning and the crew sheet. Look for a high confidence label on the size and an unknown confidence on the estimated weight. Check both languages. |

## Read a paper inventory

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2545–2568 Bring a printed list into a room | [Domain · PrintedList](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PrintedListTests.swift), [Data · PrintedPage](../../ios/Packages/HomerData/Tests/HomerDataTests/PrintedPageTests.swift), [Data · RoomListStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/RoomListStorageTests.swift) | Photograph one invented list. Leave a repeated line behind, type an uncertain count and confirm only two rows. Check the room offline after restart. |

## Count in one photo

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2569–2592 Count from one room photo | [Domain · PhotoTally](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PhotoTallyTests.swift), [Data · PhotoTallySession](../../ios/Packages/HomerData/Tests/HomerDataTests/PhotoTallySessionTests.swift), [Data · QuickRoomStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/QuickRoomStorageTests.swift) | Mark two chairs in a test picture. Add a carton with the button, undo one mark and check both the draft and the final total after restarting. |

## Review an online recipient

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2593–2612 See who receives a request | [Domain · OnlineDisclosure](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/OnlineDisclosureTests.swift), [Data · OnlineTools](../../ios/Packages/HomerData/Tests/HomerDataTests/OnlineToolsTests.swift), [Data · QuoteReviewStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/QuoteReviewStorageTests.swift), [Data · SharedQuoteFigureStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/SharedQuoteFigureStorageTests.swift) | Upgrade a test installation. Check the local PDF and previous results, then decline online analysis. Check both published links only after they are configured. |

## Recover an interrupted carton scan

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2613–2632 Finish a batch without the camera | [Domain · LabelScanFlow](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/LabelScanFlowTests.swift), [Domain · BoxHandoff](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxHandoffTests.swift), [Data · BoxHandoffStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxHandoffStorageTests.swift), [Data · CrewHandoutPDF](../../ios/Packages/HomerData/Tests/HomerDataTests/CrewHandoutPDFTests.swift), [Paper · check-carton-label.py](../../scripts/check-carton-label.py) | Use [a printed number mid-batch](ios-rehearsal.md#continue-a-batch-by-number) to complete a mixed list. Check duplicate number warnings, live camera denial, stale comparisons, scanner interruption and a relaunch. |

## Reject an unreadable photo

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2633–2642 Verify the actual picture | [Data · CaptureImagePipeline](../../ios/Packages/HomerData/Tests/HomerDataTests/CaptureImagePipelineTests.swift), [Data · InventoryImagePrep](../../ios/Packages/HomerData/Tests/HomerDataTests/InventoryImagePrepTests.swift), [Data · PrintedPage](../../ios/Packages/HomerData/Tests/HomerDataTests/PrintedPageTests.swift), [Data · PhotoTallySession](../../ios/Packages/HomerData/Tests/HomerDataTests/PhotoTallySessionTests.swift) | Run the [independent image check](room-scan.md#check-the-pixels-in-a-picture). Check ordinary images, both encoders and refusal of bad input on devices. |

## Keep the right picture

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2643–2660 Keep a room picture or just count | [Data · RoomPhoto](../../ios/Packages/HomerData/Tests/HomerDataTests/RoomPhotoTests.swift), [Domain · RoomPlanAvailability](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomPlanAvailabilityTests.swift), [Data · PhotoTallySession](../../ios/Packages/HomerData/Tests/HomerDataTests/PhotoTallySessionTests.swift) | Try [the two camera choices](room-scan.md#keep-a-picture-or-just-count). Check the actual pixels, save, sync and recovery with online recognition off and a second move from the same home. |

## Check the local readers

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2661–2676 Try the readers on this device | [Domain · ScannerCheck](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScannerCheckTests.swift), [Data · ScannerExamples](../../ios/Packages/HomerData/Tests/HomerDataTests/ScannerExamplesTests.swift) | Run [the local examples](room-scan.md#check-scanning-without-a-move) before entering an address. Compare the reports with actual camera and paper use. |

## Count from a picture in the guide

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2677–2698 Count from a picture in the guide | [Guide · phototally](../../kit/test/phototally.test.mjs), [Guide · photofile](../../kit/test/photofile.test.mjs), [Guide · photocontrols](../../kit/test/photocontrols.test.mjs) | [Try a drawing and a portrait photo](../architecture/count-a-room.md#test-on-a-computer). Check orientation, resizing, the keyboard, interrupted selection and the reopened copy. |

## Review every page

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2699–2724 Scan a page or keep paperwork | [Data · DocumentCamera](../../ios/Packages/HomerData/Tests/HomerDataTests/DocumentCameraTests.swift), [Data · CameraOrientation](../../ios/Packages/HomerData/Tests/HomerDataTests/CameraOrientationTests.swift), [Data · PaperworkSession](../../ios/Packages/HomerData/Tests/HomerDataTests/PaperworkSessionTests.swift) | [Scan and reopen two sheets](room-scan.md#check-the-document-camera) on a phone and tablet. Test a denied camera, a missing page, screen lock and the inventory limit. |

## Type from the page

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2725–2748 Use the photo when the reader misses a line | [Domain · PrintedList](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PrintedListTests.swift), [Data · ManualPaper](../../ios/Packages/HomerData/Tests/HomerDataTests/ManualPaperTests.swift) | [Turn a photo and type a missed line](room-scan.md#type-from-the-page). Try stopping a read, editing a count and leaving with the old list intact. |

## Read a photo in the guide

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2749–2768 Type beside a paper inventory | [Guide · paperwindow](../../kit/test/paperwindow.test.mjs), [Guide · papercontrols](../../kit/test/papercontrols.test.mjs) | [Check the phone picture](../architecture/room-lists.md#type-from-a-picture) on a phone and laptop. Check the top and bottom row, an existing list, screen locking and printing. |

## Check offer counts from a photo

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2769–2796 Check a mover’s paper list against the home | [Domain · PrintedOffer](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PrintedOfferTests.swift), [Data · OfferPaper](../../ios/Packages/HomerData/Tests/HomerDataTests/OfferPaperTests.swift), [Guide · offerphoto](../../kit/test/offerphoto.test.mjs) | [Check an estimate on paper](room-scan.md#check-an-estimate-on-paper) in both editors. Try an item number, a revised quote and a lock before confirmation. |

## Judge a scan before using it

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2797–2804 What a room scan can tell me | [Domain · RoomSurvey](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomSurveyTests.swift), [AI · inventory-from-capture](../../packages/ai/test/inventory-from-capture.test.ts), [AI · walkthrough-step](../../packages/ai/test/walkthrough-step.test.ts) | [Check floor bounds](room-scan.md#check-floor-bounds) with a tape. Use the saved scan offline and listen to the same object in review. |

## When the room camera cannot open

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2805–2810 When the room camera cannot open | [Domain · RoomScanStart](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomScanStartTests.swift), [check-ios-resources.py](../../scripts/check-ios-resources.py), [test_ios_resources.py](../../scripts/test_ios_resources.py) | [Try the failure and retry](room-scan.md#when-the-room-camera-cannot-open) and repeat with permission changes, backgrounding and a saved chair. |

## Use a camera only while the preview is active

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2811–2824 Use a camera only while the preview is active | [Data · CameraAdmission](../../ios/Packages/HomerData/Tests/HomerDataTests/CameraAdmissionTests.swift), [Data · CameraFrameWindow](../../ios/Packages/HomerData/Tests/HomerDataTests/CameraFrameWindowTests.swift), [Data · LiveRoom](../../ios/Packages/HomerData/Tests/HomerDataTests/LiveRoomTests.swift), [Data · CartonRun](../../ios/Packages/HomerData/Tests/HomerDataTests/CartonRunTests.swift), [Domain · LabelScanFlow](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/LabelScanFlowTests.swift) | [Try a buffered picture](room-scan.md#catch-an-interruption-or-a-buffered-picture), foreground changes and a stop before the first preview. Reopen an earlier result. |

## See detail in either direction

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2825–2836 See detail in either direction | [Data · WalkthroughImageDetail](../../ios/Packages/HomerData/Tests/HomerDataTests/WalkthroughImageDetailTests.swift), [Data · CameraFrameWindow](../../ios/Packages/HomerData/Tests/HomerDataTests/CameraFrameWindowTests.swift), [Data · WalkthroughKeyframeDecision](../../ios/Packages/HomerData/Tests/HomerDataTests/WalkthroughKeyframeDecisionTests.swift), [Data · LiveRoom](../../ios/Packages/HomerData/Tests/HomerDataTests/LiveRoomTests.swift), [Data · CartonRun](../../ios/Packages/HomerData/Tests/HomerDataTests/CartonRunTests.swift) | [Rotate a clear view](room-scan.md#rotate-a-clear-view) with a shelf edge or carton seams, then defocus. Compare the same view with the lamp on and off. |

## Test Apple hardware without a move

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2837–2856 Test Apple hardware without a move | [Data · CameraModule](../../ios/Packages/HomerData/Tests/HomerDataTests/CameraModuleTests.swift), [test_camera_kit.py](../../scripts/test_camera_kit.py), [check-camera-modules.swift](../../scripts/check-camera-modules.swift), [check-camera-kit.sh](../../scripts/check-camera-kit.sh) | [Run Camera Check](camera-check.md) on a test iPhone and iPad. Compare with a tape and both printed lists. Repeat every exercise in the signed Homer build. |

## Hide a private screen in the right window

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2857–2870 Hide a private screen in the right window | [Domain · ScenePrivacy](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScenePrivacyTests.swift), [test_ios_resources.py](../../scripts/test_ios_resources.py), [test_camera_kit.py](../../scripts/test_camera_kit.py) | [Protect two windows](room-scan.md#protect-two-windows). Interrupt the camera, restore one window and inspect both app-switcher thumbnails. |

## Keep a local trial separate from release evidence

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2871–2886 Keep a local trial separate from release evidence | [test-scan-log.mjs](../../scripts/test-scan-log.mjs), [test_owner_packet.py](../../scripts/test_owner_packet.py) | [Record separate results](room-scan.md#record-one-trial-privately). Try a blocked download and print a partial record from each page with VoiceOver active. |

## Resolve conflicting release records

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2887–2896 Resolve conflicting release records | [test_release_preparation.py](../../scripts/test_release_preparation.py) | Compare a failed device attempt and a later repeat. Check which results count and test recovery separately. |

## Read a scan beside a tape measure

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2897–2908 Read a scan beside a tape measure | [Domain · RoomMeasurement](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomMeasurementTests.swift) | Run the [UI rehearsal](../../ios/HomerUITests/HomerUITests.swift). [Change units](room-scan.md#change-the-scale-without-changing-the-scan) before saving and when reopening without LiDAR. Compare each axis with a tape and listen to the result. |

## Use large print at a workshop

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2909–2920 Use large print at a workshop | [test_facilitator.py](../../scripts/test_facilitator.py), [test_owner_packet.py](../../scripts/test_owner_packet.py) | [Check both sizes](../../scripts/check-workshop-print.py). Print just the Spanish sides and run the 12-minute exercise with a local speaker before sharing. |

## Let one tester try a fictional move

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2921–2932 Let one tester try a fictional move | [test_tester_pack.py](../../scripts/test_tester_pack.py), [test_owner_packet.py](../../scripts/test_owner_packet.py) | Host one task. Use the goal alone, offer a hint if needed and verify a real printout against the plain text. |

## Record the installed build

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2933–2944 Record the installed build | [Domain · ScannerCheck](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScannerCheckTests.swift), [test-scan-log.mjs](../../scripts/test-scan-log.mjs), [test_camera_kit.py](../../scripts/test_camera_kit.py) | Use [two separate sheets](room-scan.md#record-one-trial-privately). Compare the three numbers to each installed build at large text and with VoiceOver. |

## Choose one piece in a shared room

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2945–2956 Choose one piece in a shared room | [Domain · RoomSurvey](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomSurveyTests.swift), [Data · RoomSurveySave](../../ios/Packages/HomerData/Tests/HomerDataTests/RoomSurveySaveTests.swift) | [Try two matching chairs](room-scan.md). Clear choices, undo, keep one and check with VoiceOver before saving. Verify the evidence again after restart. |

## Read across the quantity column

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2957–2972 Read across the quantity column | [Domain · PrintedList](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PrintedListTests.swift), [Data · PrintedPage](../../ios/Packages/HomerData/Tests/HomerDataTests/PrintedPageTests.swift), [Data · OfferPaper](../../ios/Packages/HomerData/Tests/HomerDataTests/OfferPaperTests.swift) | [Try rows with leading numbers](room-scan.md#check-a-possible-row-number). Deliberately hide a column and check manual entry. |

## Check the printed practice pages on a Mac

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2973–2984 Check the printed practice pages on a Mac | [check-camera-print.swift](../../scripts/check-camera-print.swift), [check-camera-kit.sh](../../scripts/check-camera-kit.sh), [test_camera_kit.py](../../scripts/test_camera_kit.py) | [Check the printed examples](camera-check.md#check-the-printed-examples-on-a-mac) and repeat both languages on physical devices using the same sheets. |

## Use the tape at hand

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2985–2996 Use the tape at hand | [test-scan-log.mjs](../../scripts/test-scan-log.mjs) | [Record three scans](room-scan.md#match-the-tape-and-device). Compare the units, signed differences and an interrupted attempt with a second person and a saved copy. |

## Ask the office what is still open

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B2997–3008 Ask the office what is still open | [test_facilitator.py](../../scripts/test_facilitator.py), [test_owner_packet.py](../../scripts/test_owner_packet.py), [check-workshop-print.py](../../scripts/check-workshop-print.py) | Practice the callback in the host’s language, with no dialing. Review the routes and drafts. |

## Match an attachment to a reader

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3009–3020 Match an attachment to a reader | [test-handoff.mjs](../../scripts/test-handoff.mjs), [test_owner_packet.py](../../scripts/test_owner_packet.py) | Compare the ZIPs. Try the wrong reader, cancel a selection and verify the original. Send nothing during rehearsal. |

## Keep the X in an item name

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3021–3032 Keep the X in an item name | [RoomList](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomListTests.swift), [lists](../../kit/test/lists.test.mjs), [roster](../../kit/test/roster.test.mjs), [check-guide-engine.mjs](../../scripts/check-guide-engine.mjs) | [Try the three lines](../architecture/room-lists.md#check-a-number-at-the-start-of-a-name). Confirm the new count after editing and check the warning at large type. |

## Review what the phone asks for

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3033–3040 Review what the phone asks for | [test_ios_resources.py](../../scripts/test_ios_resources.py), [test_release_preparation.py](../../scripts/test_release_preparation.py) | [Check the first camera prompt](ios-resources.md#check-what-the-phone-can-ask-for) on each approved device. Check the extension and generated samples with no camera permission. |

## Keep earlier problems in view

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3041–3048 Keep earlier problems in view | [test-scan-log.mjs](../../scripts/test-scan-log.mjs) | [Record one trial privately](room-scan.md#record-one-trial-privately), correct an entry and save it. Use a separate copy for the repeat. Compare the original with the saved and printed notes. |

## Check text copied from a photo

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3049–3060 Check text copied from a photo | [copied](../../kit/test/copied.test.mjs), [bundle](../../kit/test/bundle.test.mjs), [check-guide-engine.mjs](../../scripts/check-guide-engine.mjs) | [Check the copied lines](../../kit/README.md#check-text-copied-from-a-photo) on a private device. Try manual input and a real text selection. Check both languages, error focus and the final confirmation. |

## Finish a move during review

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3061–3064 Finish a move during review | [Data · ClosedInventory](../../ios/Packages/HomerData/Tests/HomerDataTests/ClosedInventoryTests.swift), [Data · GuidedSave](../../ios/Packages/HomerData/Tests/HomerDataTests/GuidedSaveTests.swift) | [Finish a move](room-scan.md#finish-a-move-during-review) on the other phone while a room, camera, selection or confirmation is open. |

## Check three rooms together

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3065–3069 Check three rooms together | [Data · ThreeRoom](../../ios/Packages/HomerData/Tests/HomerDataTests/ThreeRoomTests.swift), [Domain · RoomPlanScale](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomPlanScaleTests.swift) | [Check three rooms together](room-scan.md#check-three-rooms-together) with a tape. Keep separate notes for what the phone detected, what is saved and what is moving. |

## Resume a review from the room list

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3070–3080 Resume a review from the room list | [Domain · InventoryProgress](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/InventoryProgressTests.swift), [Data · UnfinishedReviews](../../ios/Packages/HomerData/Tests/HomerDataTests/UnfinishedReviewsTests.swift) | Run the [UI rehearsal](../../ios/HomerUITests/HomerUITests.swift). [Resume a review](room-scan.md#resume-a-review) and [try a new launch](ios-rehearsal.md#resume-one-scan-without-a-camera) with the scanner and online services off. |

## Open the reviewed camera project

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3081–3084 Open the reviewed camera project | [test_camera_kit.py](../../scripts/test_camera_kit.py), [check-camera-kit.sh](../../scripts/check-camera-kit.sh) | [Verify the ZIP](camera-check.md#check-the-zip-in-one-step) on an Xcode Mac. Repeat before opening the project and after creating a separate working copy. Keep hardware results distinct. |

## Find gaps in a quote

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3085–3091 Find gaps in a quote | [quoteexercise](../../kit/test/quoteexercise.test.mjs), [bundle](../../kit/test/bundle.test.mjs), [check-guide-controls.py](../../scripts/check-guide-controls.py) | [Find gaps in a quote](../../kit/README.md#find-gaps-in-a-quote), [guide controls](guide-controls.md#find-gaps-in-a-quote--b30853091) |

## From a scan to a written quote

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3092–3098 From a scan to a written quote | [Data · SurveyExchange](../../ios/Packages/HomerData/Tests/HomerDataTests/SurveyExchangeTests.swift), [bundle](../../kit/test/bundle.test.mjs), [test_handoffs.py](../../scripts/test_handoffs.py) | [Rehearse the handoff](seattle.md#can-the-two-clients-exchange-work), then [try the file on two devices](ios-rehearsal.md#take-a-list-to-a-computer). |

## Choose moving items from the computer list

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3099–3104 Choose moving items from the computer list | [Domain · PhoneList](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PhoneListTests.swift), [Data · PhoneListStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/PhoneListStorageTests.swift) | Run the [UI rehearsal](../../ios/HomerUITests/HomerUITests.swift). [Move a scanned chair to the computer list](ios-rehearsal.md#move-a-scanned-chair-to-the-computer-list) and check the selection in Files. |

## Keep an interrupted carton scan out of the record

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3105–3112 Keep an interrupted carton scan out of the record | [Domain · BoxHandoff](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxHandoffTests.swift), [Data · BoxHandoffStorage](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxHandoffStorageTests.swift), [test_tester_pack.py](../../scripts/test_tester_pack.py) | [Try the first label](room-scan.md#keep-the-first-label-in-the-right-move), then run one short task. |

## Try two tags without tapping

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3113–3116 Try two tags without tapping | [check-camera-modules.swift](../../scripts/check-camera-modules.swift), [test-scan-log.mjs](../../scripts/test-scan-log.mjs), [test_camera_kit.py](../../scripts/test_camera_kit.py) | [Collect both tags](camera-check.md#collect-both-tags) on the same device, then check a separate recorded attempt. |

## Try the guide without coaching

| Criteria | Start with these checks | What to try in person |
| --- | --- | --- |
| B3117–3122 Try the guide without coaching | [test_first_use.py](../../scripts/test_first_use.py), [test_owner_packet.py](../../scripts/test_owner_packet.py), [bundle](../../kit/test/bundle.test.mjs) | [Choose one card](first-use.md#cards-for-the-person-trying-it) and [observe a first attempt](first-use.md#proposed-decision-rule). |
