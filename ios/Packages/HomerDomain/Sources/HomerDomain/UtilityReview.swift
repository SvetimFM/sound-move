// Generated from kit/src/services.mjs by node kit/make-services.mjs.
// The answers live only in this sheet. Only a separately reviewed day can be kept.
import Foundation

public struct UtilityWords: Sendable {
    public enum Phrase: String, CaseIterable, Sendable {
        case launch
        case title
        case close
        case old
        case new
        case checkOld
        case checkNew
        case switchNotice
        case scam
        case pause
        case callback
        case customerService
        case scamSource
        case billHelp
        case support
        case cityPortal
        case electricitySource
        case ownerSource
        case movingSource
        case opens
        case privacy
        case temporary
        case role
        case unsure
        case renter
        case owner
        case electric
        case cityLight
        case another
        case payer
        case direct
        case shared
        case water
        case spu
        case checklist
        case change
        case leaving
        case arriving
        case ask
        case askOld
        case askNew
        case powerHeading
        case waterHeading
        case finish
        case verifyPower
        case reportPower
        case otherPower
        case endDirect
        case startDirect
        case othersAccount
        case findPayer
        case verifyWater
        case tenantWater
        case tenantOld
        case tenantNew
        case ownerWater
        case ownerOld
        case ownerNew
        case unsureWater
        case otherWater
        case split
        case proof
        case cityHeading
        case disclaimer
        case printSteps
        case dateHeading
        case dateIntro
        case timing
        case fallback
        case dateSeparate
        case conflict
        case previousDate
        case day
        case chooseDate
        case editDate
        case clearDate
        case reviewDate
        case reminder
        case startNow
        case loadDay
        case unloadDay
        case saveDay
        case beginDay
        case back
        case saved
        case saveCopy
        case invalid
        case failure
        case stale
    }
    public let spanish: Bool
    public static let phone = "206-684-3000"
    public init(spanish: Bool = false) { self.spanish = spanish }
    public subscript(_ key: Phrase) -> String {
        switch key {
        case .launch: spanish ? "Servicios y cobros sospechosos" : "Utilities & suspicious bills"
        case .title: spanish ? "Luz, agua y facturas" : "Power, water & bills"
        case .close: spanish ? "Cerrar" : "Close"
        case .old: spanish ? "Vivienda anterior" : "Old home"
        case .new: spanish ? "Nueva vivienda" : "New home"
        case .checkOld: spanish ? "Revisar la vivienda anterior" : "Check the old home"
        case .checkNew: spanish ? "Revisar la nueva vivienda" : "Check the new home"
        case .switchNotice: spanish ? "Al cambiar de vivienda se borran estas respuestas." : "Switching homes clears these answers."
        case .scam: spanish ? "¿Te llaman y amenazan con cortar el servicio?" : "A caller threatens a shutoff?"
        case .pause: spanish ? "Cuelga. No abras enlaces, no compartas códigos ni pagues por aplicación o tarjeta prepagada. City Light no te llamará para exigir un pago inmediato ni datos financieros." : "Hang up. Don’t follow a link, share a code or pay by app or prepaid card. City Light won’t call demanding immediate payment or financial details."
        case .callback: spanish ? "Verifica con tu proveedor usando una factura de confianza. Para Seattle City Light o SPU, llama directamente a la Ciudad." : "Check with your provider using a trusted bill. For Seattle City Light or SPU, call the city directly."
        case .customerService: spanish ? "Atención al cliente de Seattle" : "Seattle customer service"
        case .scamSource: spanish ? "Alertas de fraude de City Light" : "City Light scam alerts"
        case .billHelp: spanish ? "Ayuda de Seattle para pagar facturas" : "Seattle bill assistance"
        case .support: spanish ? "Pide a la Ciudad atención gratuita en tu idioma, un plan de pagos o información sobre el programa de descuentos Utility Discount Program." : "Ask Seattle customer service for free language help, a payment plan or information on the Utility Discount Program."
        case .cityPortal: spanish ? "Seattle · iniciar o terminar el servicio" : "Seattle · start or stop service"
        case .electricitySource: spanish ? "City Light · cambio de ocupantes" : "City Light · change of occupancy"
        case .ownerSource: spanish ? "SPU · cuentas de propietarios e inquilinos" : "SPU · owner and renter accounts"
        case .movingSource: spanish ? "Seattle · mudanza y facturas finales" : "Seattle · moving and final bills"
        case .opens: spanish ? "se abre en otra pestaña" : "opens in a new tab"
        case .privacy: spanish ? "Consulta una factura o pregunta a la administración. El nombre de la ciudad no basta para identificar al proveedor. Da los datos de cuenta y pago solo al proveedor." : "Check a bill or ask the building manager. A city name alone can’t identify the provider. Leave account and payment details with the provider."
        case .temporary: spanish ? "Las respuestas se borran al cerrar." : "Answers clear when you close."
        case .role: spanish ? "En esta vivienda, ¿eres…?" : "At this home, are you…"
        case .unsure: spanish ? "No lo sé" : "Not sure"
        case .renter: spanish ? "Inquilino o inquilina" : "A renter"
        case .owner: spanish ? "Propietario o propietaria" : "An owner"
        case .electric: spanish ? "¿Quién suministra la electricidad?" : "Who supplies electricity?"
        case .cityLight: spanish ? "Seattle City Light" : "Seattle City Light"
        case .another: spanish ? "Otro proveedor" : "Another provider"
        case .payer: spanish ? "¿Quién es titular de la cuenta de luz?" : "Who holds the electricity account?"
        case .direct: spanish ? "Mi hogar o yo" : "Me or my household"
        case .shared: spanish ? "Otra persona o el edificio" : "Another party, like the building"
        case .water: spanish ? "¿Gestiona Seattle Public Utilities (SPU) el agua, el alcantarillado o los residuos aquí?" : "Does Seattle Public Utilities (SPU) handle water, sewer or waste here?"
        case .spu: spanish ? "SPU para uno o más" : "SPU for at least one service"
        case .checklist: spanish ? "Ver mi lista" : "See my checklist"
        case .change: spanish ? "Cambiar respuestas" : "Change answers"
        case .leaving: spanish ? "Antes de irte" : "Before you leave"
        case .arriving: spanish ? "Antes de mudarte" : "Before you move in"
        case .ask: spanish ? "Qué preguntar" : "What to ask"
        case .askOld: spanish ? "«¿Cuándo termina mi responsabilidad? ¿Qué lectura hace falta, quién recibe la última factura y cómo confirmo que se cerró o transfirió la cuenta?»" : "“When does my responsibility end? What reading is needed, who gets the final bill and how can I confirm the account is closed or transferred?”"
        case .askNew: spanish ? "«¿Desde cuándo soy responsable? ¿Cómo evitamos un corte? ¿Qué cargos hay y cuándo llegará la primera factura?»" : "“When does my responsibility start? How do we keep service on? What fees apply and when should I expect the first bill?”"
        case .powerHeading: spanish ? "Electricidad" : "Electricity"
        case .waterHeading: spanish ? "Agua, alcantarillado y residuos" : "Water, sewer & waste"
        case .finish: spanish ? "Antes de colgar" : "Before you hang up"
        case .verifyPower: spanish ? "Identifica al proveedor en una factura de confianza o pregunta a la administración. Llama al número oficial para confirmar quién debe avisar del cambio." : "Find the provider on a trusted bill or ask the manager. Call its published number to confirm who needs to report the change."
        case .reportPower: spanish ? "Avisa cuanto antes a City Light. Pide tanto a propietarios como a inquilinos que informen de cambios de ocupación o propiedad en un plazo de 10 días hábiles." : "Notify City Light promptly. It asks both owners and tenants to report occupancy or ownership changes within 10 business days."
        case .otherPower: spanish ? "Consulta al proveedor de luz con qué antelación debes avisar y cómo informar de la mudanza." : "Check the electricity provider’s own notice period and how to report the move."
        case .endDirect: spanish ? "Confirma el último día de tu cuenta y adónde llegará la última factura. Da tu dirección de reenvío solo por un medio verificado." : "Confirm the last day on your account and where the final bill will go. Give a forwarding address only through a verified channel."
        case .startDirect: spanish ? "Pide al proveedor que confirme por escrito el día de inicio. Compara esa fecha con la primera factura." : "Ask the provider to confirm the start day in writing. Check the first bill against that day."
        case .othersAccount: spanish ? "Pregunta al titular cómo se calcula tu parte y por qué días. Deja que esa persona haga los cambios en su cuenta." : "Ask the account holder how your share is calculated and for which days. Leave changes to their account to them."
        case .findPayer: spanish ? "Revisa el contrato antes de abrir o cerrar una cuenta. ¿Quién la gestiona y quién paga?" : "Check the lease or agreement before opening or closing anything. Who handles the account, and who pays?"
        case .verifyWater: spanish ? "Verifica cada servicio por separado con la administración o en una factura reciente. Pregunta qué cargos están incluidos y cómo confirmar tus fechas." : "Check each service separately with the property manager or a recent bill. Ask which charges are included and how to confirm your dates."
        case .tenantWater: spanish ? "Solo los propietarios pueden abrir cuentas residenciales de agua, alcantarillado y residuos con SPU. Si te piden abrir una, consulta primero a SPU. El contrato puede asignarte cargos." : "Only owners can open SPU residential water, sewer and waste accounts. If asked to open one, pause and check with SPU. Your lease may still assign charges to you."
        case .tenantOld: spanish ? "Pide al propietario el desglose de tu última parte y las fechas que cubre. Si tenías acceso en línea, pregunta a SPU cómo retirarlo." : "Ask the owner for an itemized final share and the dates covered. If you had online access, ask SPU about removing it."
        case .tenantNew: spanish ? "Pide al propietario que te explique el reparto de cargos y que solicite a SPU una copia para ti." : "Ask the owner to explain the bill split and request a copy for you from SPU."
        case .ownerWater: spanish ? "Confirma qué cuentas residenciales de SPU gestionas como propietario. Consulta con la asociación si el edificio comparte la factura." : "Confirm which SPU residential accounts you handle as owner. Check with the association if the building has a shared bill."
        case .ownerOld: spanish ? "Si cambia la propiedad, confirma con SPU la fecha efectiva, la lectura final y la dirección de reenvío. Si sigues siendo titular de la propiedad, pregunta qué debes actualizar." : "If ownership changes, confirm the effective day with SPU, any final reading and the forwarding address. If you still own the home, ask what needs updating."
        case .ownerNew: spanish ? "Confirma la fecha de apertura o transferencia, los cargos y cómo se recogerán los residuos." : "Confirm the opening or transfer day, any fees and the waste collection arrangements."
        case .unsureWater: spanish ? "Los propietarios abren las cuentas residenciales de agua, alcantarillado y residuos de SPU. Antes de cambiar algo, consulta con SPU y la administración." : "SPU residential water, sewer and waste accounts are opened by owners. Check with SPU and the property manager before making a change."
        case .otherWater: spanish ? "Pregunta a cada proveedor o a la administración quién gestiona la cuenta, qué días te corresponden y cómo se dividen los cargos." : "Ask each provider or manager who handles the account, which days you pay for and how the charges are split."
        case .split: spanish ? "Para servicios ajenos a SPU, consulta directamente a cada proveedor." : "For services outside SPU, check directly with each provider."
        case .proof: spanish ? "Pide confirmación escrita de las fechas y guárdala con las facturas. Consulta aparte el gas, internet y los demás servicios." : "Request written confirmation of the dates. Keep it with your bills. Check gas, internet and any other service separately."
        case .cityHeading: spanish ? "Contactos de Seattle" : "Seattle contacts"
        case .disclaimer: spanish ? "Homer no se ha comunicado con ningún proveedor." : "Homer has not contacted a provider."
        case .printSteps: spanish ? "Imprimir esta lista" : "Print this checklist"
        case .dateHeading: spanish ? "Fecha de servicios" : "Utility date"
        case .dateIntro: spanish ? "Elige el día en que cambia la responsabilidad en esta vivienda. Puede ser distinto del día del camión. Para otra fecha, añade un recordatorio aparte." : "Choose the day responsibility changes at this home. It can differ from the truck date. For a separate service day, add an ordinary reminder."
        case .timing: spanish ? "Homer sugiere empezar 14 días naturales antes. Consulta ahora los plazos del proveedor." : "Homer suggests starting 14 calendar days ahead. Check the provider's own deadlines now."
        case .fallback: spanish ? "Sin fecha de servicios, el aviso anticipado se basa en el primer día previsto del camión en esta vivienda, si se conoce." : "Without a utility date, the early reminder uses the first planned truck day at this home, if known."
        case .dateSeparate: spanish ? "Homer guarda la vivienda, la fecha y las versiones anteriores en tu cronología. Se reabre la revisión de servicios de esta vivienda. No se guardan tus respuestas." : "Homer keeps the home, day and earlier versions on your timeline. This reopens the utility check for this home. No answers go with it."
        case .conflict: spanish ? "Hay fechas en conflicto. Revísalas en la cronología antes de editar." : "There are competing dates. Check them on the timeline before editing."
        case .previousDate: spanish ? "Fecha de servicios actual" : "Current utility date"
        case .day: spanish ? "Fecha de servicios para guardar" : "Utility date to keep"
        case .chooseDate: spanish ? "Elegir el día" : "Choose a day"
        case .editDate: spanish ? "Cambiar la fecha" : "Change the date"
        case .clearDate: spanish ? "Borrar" : "Clear"
        case .reviewDate: spanish ? "Revisar fecha" : "Review date"
        case .reminder: spanish ? "Inicio sugerido" : "Suggested start"
        case .startNow: spanish ? "Empieza ahora" : "Start now"
        case .loadDay: spanish ? "Primer día de recogida" : "First pickup day"
        case .unloadDay: spanish ? "Primer día de entrega" : "First delivery day"
        case .saveDay: spanish ? "Guardar en la cronología" : "Save date to timeline"
        case .beginDay: spanish ? "Añadir fecha de servicios" : "Add a utility date"
        case .back: spanish ? "Volver" : "Back"
        case .saved: spanish ? "Fecha guardada. Confirma el servicio con el proveedor." : "Utility date saved. Check the service with the provider."
        case .saveCopy: spanish ? "Guarda una copia nueva para conservar este cambio." : "Save a new copy to keep this change."
        case .invalid: spanish ? "Elige una fecha válida distinta entre 1900 y 2199." : "Choose a different, real date from 1900 to 2199."
        case .failure: spanish ? "No se pudo guardar este recordatorio. Revisa la cronología antes de volver a intentarlo." : "Couldn’t save this reminder. Check the timeline before trying again."
        case .stale: spanish ? "El plan cambió. Abre la cronología actualizada." : "This plan changed. Open the latest timeline first."
        }
    }
    public static func link(_ key: Phrase) -> URL? {
        switch key {
        case .scamSource: URL(string: "https://seattle.gov/city-light/start-or-stop-service/scams")
        case .billHelp: URL(string: "https://seattle.gov/utilities/your-services/discounts-and-incentives/utility-bill-assistance")
        case .cityPortal: URL(string: "https://myutilities.seattle.gov/")
        case .electricitySource: URL(string: "https://www.seattle.gov/city-light/start-or-stop-service")
        case .ownerSource: URL(string: "https://www.seattle.gov/utilities/your-services/accounts-and-payments/start-or-stop-services/new-to-the-area")
        case .movingSource: URL(string: "https://seattle.gov/utilities/your-services/accounts-and-payments/start-or-stop-services")
        default: nil
        }
    }
}

public struct UtilityReview: Sendable, Hashable {
    public typealias Word = UtilityWords.Phrase
    public enum Role: String, CaseIterable, Sendable {
        case unsure, renter, owner
        public var phrase: Word { Word(rawValue: rawValue)! }
    }
    public var role: Role = .unsure
    public enum Electric: String, CaseIterable, Sendable {
        case unsure, cityLight, another
        public var phrase: Word { Word(rawValue: rawValue)! }
    }
    public var electric: Electric = .unsure
    public enum Payer: String, CaseIterable, Sendable {
        case unsure, direct, shared
        public var phrase: Word { Word(rawValue: rawValue)! }
    }
    public var payer: Payer = .unsure
    public enum Water: String, CaseIterable, Sendable {
        case unsure, spu, another
        public var phrase: Word { Word(rawValue: rawValue)! }
    }
    public var water: Water = .unsure
    public let home: UtilityHome
    public init(_ home: UtilityHome = .old) { self.home = home }
    public struct Steps: Sendable, Equatable {
        public fileprivate(set) var ask: [Word] = []
        public fileprivate(set) var power: [Word] = []
        public fileprivate(set) var water: [Word] = []
        public fileprivate(set) var links: [Word] = []
    }
    public var steps: Steps {
        var result = Steps()
        if home == .old { result.ask.append(.askOld) }
        if home == .new { result.ask.append(.askNew) }
        if electric == .unsure { result.power.append(.verifyPower) }
        if electric == .cityLight { result.power.append(.reportPower) }
        if electric == .another { result.power.append(.otherPower) }
        if payer == .direct, home == .old { result.power.append(.endDirect) }
        if payer == .direct, home == .new { result.power.append(.startDirect) }
        if payer == .shared { result.power.append(.othersAccount) }
        if payer == .unsure { result.power.append(.findPayer) }
        if water == .unsure { result.water.append(.verifyWater) }
        if water == .another { result.water.append(.otherWater) }
        if water == .spu, role == .renter { result.water.append(.tenantWater) }
        if water == .spu, role == .renter, home == .old { result.water.append(.tenantOld) }
        if water == .spu, role == .renter, home == .new { result.water.append(.tenantNew) }
        if water == .spu, role == .owner { result.water.append(.ownerWater) }
        if water == .spu, role == .owner, home == .old { result.water.append(.ownerOld) }
        if water == .spu, role == .owner, home == .new { result.water.append(.ownerNew) }
        if water == .spu, role == .unsure { result.water.append(.unsureWater) }
        if water == .spu { result.water.append(.split) }
        if electric == .cityLight { result.links.append(.electricitySource) }
        if water == .spu { result.links.append(.ownerSource) }
        if !result.links.isEmpty { result.links += [.movingSource, .cityPortal] }
        return result
    }
}
