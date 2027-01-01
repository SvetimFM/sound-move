// Generated from kit/src/assistance.mjs by node kit/make-assistance.mjs.
// Public text and official numbers only. No household is required.
import Foundation

public struct TruckGuide: Sendable {
    public enum Phrase: String, CaseIterable, Sendable {
        case tools
        case saved
        case savedExplanation
        case chosen
        case start
        case compact
        case entryES
        case spanish
        case english
        case danger
        case emergency
        case language
        case carrier
        case washington
        case interstate
        case waName
        case federalName
        case waHours
        case waClock
        case waClosed
        case federalHours
        case federalClock
        case posted
        case limits
        case route
        case issue
        case held
        case heldAction
        case heldRequest
        case higher
        case higherAction
        case higherRequest
        case crew
        case crewAction
        case crewRequest
        case pressure
        case pressureAction
        case pressureRequest
        case sent
        case sentAction
        case sentRequest
        case pickup
        case pickupAction
        case pickupRequest
        case ask
        case askOffice
        case askProvider
        case show
        case keep
        case details
        case agreement
        case payment
        case refusal
        case history
        case talk
        case call
        case incidentDay
        case waFacts
        case billNumber
        case nextContact
        case interpret
        case missing
        case online
        case waHelp
        case federalHelp
        case federalRefusal
        case federalFAQ
        case recover
        case cityEmergency
        case privacy
        case paper
        case print
        case more
        case returnToWork
        case close
        case external
        case offline
    }
    public let spanish: Bool
    public init(spanish: Bool = false) { self.spanish = spanish }
    public subscript(_ phrase: Phrase) -> String {
        switch phrase {
        case .tools: spanish ? "Consultas y cálculos (en inglés)" : "Checks and calculators"
        case .saved: spanish ? "Revisar mi mudanza o anotar un problema (en inglés)" : "Review this move or log a problem"
        case .savedExplanation: spanish ? "Se mostrarán los datos de su mudanza. Evite que otras personas los vean." : "This opens the details of your current move. For privacy, keep them out of view of others."
        case .chosen: spanish ? "Según la ruta guardada · confirme todo el viaje" : "For the route on file · confirm the whole trip"
        case .start: spanish ? "¿Retienen sus cosas o cambió el precio?" : "Goods held or price changed?"
        case .compact: spanish ? "Ayuda con la mudanza" : "Help at the truck"
        case .entryES: spanish ? "Ayuda en español" : "Help in Spanish"
        case .spanish: spanish ? "Español" : "Español"
        case .english: spanish ? "English" : "English"
        case .danger: spanish ? "¿Peligro inmediato en EE. UU.? Póngase a salvo y llame al 911." : "In immediate danger in the US? Get to safety and call 911."
        case .emergency: spanish ? "Cómo pedir un intérprete en Seattle" : "How to ask for an interpreter in Seattle"
        case .language: spanish ? "Indique su ubicación al 911. Diga en inglés el tipo de emergencia y el idioma. Por ejemplo, si necesita policía e intérprete de español, diga “Police. Spanish.” Si es seguro, siga en la línea." : "Tell 911 your location. Say the emergency and your language in English. For example, for police help in Spanish, say “Police. Spanish.” Stay on the line if safe."
        case .carrier: spanish ? "Si contrató una mudanza, cuente todo el viaje." : "For a household mover, use the whole trip."
        case .washington: spanish ? "Dentro de Washington" : "Within Washington"
        case .interstate: spanish ? "Entre estados de EE. UU." : "Between US states"
        case .waName: spanish ? "UTC de Washington" : "Washington UTC"
        case .federalName: spanish ? "FMCSA" : "FMCSA"
        case .waHours: spanish ? "Lun, mié, vie · hora del Pacífico" : "Mon, Wed, Fri · Pacific time"
        case .waClock: spanish ? "9:00–12:30 y 13:30–16:00" : "9 am–12:30 pm and 1:30–4 pm"
        case .waClosed: spanish ? "La línea de quejas de la UTC cierra martes y jueves. Si es seguro, hable primero con un supervisor de la empresa." : "The UTC complaint line closes Tuesdays and Thursdays. If safe, try the company’s supervisor first."
        case .federalHours: spanish ? "Lun a vie · hora del Este" : "Mon–Fri · Eastern time"
        case .federalClock: spanish ? "8:00–20:00" : "8 am–8 pm"
        case .posted: spanish ? "Los horarios pueden cambiar. Si la línea está cerrada, anote lo ocurrido con la fecha y use el formulario de quejas cuando tenga conexión." : "Published hours can change. If the line is closed, keep a dated note and use the online complaint option when connected."
        case .limits: spanish ? "¿No sabe a quién llamar?" : "Unsure which line fits?"
        case .route: spanish ? "Un tramo local puede ser parte de una mudanza entre estados. Consulte a la agencia sobre todo el viaje. Dentro de otro estado, consulte a su oficina de transporte o del consumidor. Si solo alquiló un vehículo, almacenó bienes o contrató ayuda, consulte al proveedor." : "A local leg can be part of an interstate shipment. Ask the agency about the whole trip. Within another state, ask its transportation or consumer office. For rental, storage or labor only, check with that provider."
        case .issue: spanish ? "¿Qué pasó?" : "What happened?"
        case .held: spanish ? "No me entregan mis cosas" : "They won’t release my things"
        case .heldAction: spanish ? "Si es seguro, pida una respuesta por escrito. Guarde las negativas a entregar sus bienes o indicar dónde están. Conserve pruebas del pago hecho u ofrecido." : "If safe, ask for a written answer. Save any refusal to deliver or give a location. Keep proof of payment you made or offered."
        case .heldRequest: spanish ? "¿Dónde están mis pertenencias? Por favor, indique por escrito el motivo de la retención, el monto y las condiciones de entrega y el teléfono de un supervisor." : "Where are my belongings? Please send me the written reason for the hold, the amount and conditions for release, and a supervisor’s number."
        case .higher: spanish ? "Subió el precio" : "The price went up"
        case .higherAction: spanish ? "Si es seguro, pida una pausa. Guarde el presupuesto original y cada cambio. Anote qué han cargado. No firme en blanco, casi en blanco ni bajo presión." : "If safe, ask for a pause. Keep the original estimate and every revision. Note what’s loaded. Don’t sign a blank or mostly blank form or sign under pressure."
        case .higherRequest: spanish ? "Por favor, detalle cada cambio, tarifa, cantidad, pago acreditado y autorización en que se basó. ¿Cuál es el total y cuánto pide ahora? Solo solicito información." : "Please list each change, rate, quantity, payment credited and the approval you relied on. What is the total, and how much are you asking for now? I’m asking for information only."
        case .crew: spanish ? "No reconozco al equipo" : "I don’t recognize the crew"
        case .crewAction: spanish ? "Si es seguro, haga una pausa antes de entregar sus bienes. Busque por su cuenta el teléfono de la empresa y llame. Un intermediario pudo contratar a otro transportista." : "If safe, pause the handoff. Find the mover’s office independently and call it. A broker may have arranged a different carrier."
        case .crewRequest: spanish ? "¿Qué transportista está a cargo de mi mudanza? Confirme su nombre legal, registro, camión, equipo y el nombre de la empresa que recibirá el pago." : "Which carrier has my shipment? Please confirm its legal name, registration, truck, crew and the name of the company to be paid."
        case .pressure: spanish ? "Me exigen dinero o un código" : "They want money or a code now"
        case .pressureAction: spanish ? "Detenga la transferencia. Nunca comparta códigos de acceso o verificación bancaria. Evite los enlaces, códigos QR y teléfonos del mensaje. Llame a la empresa a un número que haya buscado por su cuenta." : "Pause the transfer. Never share a sign-in or bank verification code. Avoid links, QR codes and callback numbers in the request. Call the office at a number you found independently."
        case .pressureRequest: spanish ? "¿Su oficina hizo esta solicitud? Confirme por escrito quién recibe el dinero, cómo se paga, el monto y el recibo." : "Did your office request this? Please confirm the payee, method, amount and receipt in writing."
        case .sent: spanish ? "Envié dinero o compartí un código" : "I sent money or shared a code"
        case .sentAction: spanish ? "¿Sospecha una estafa? Use ahora su aplicación habitual de banco o pagos, o llame al número de su tarjeta. Si dio un código, contacte al proveedor de la cuenta. Guarde el número de caso. Puede que no recupere su dinero. Desconfíe de quien cobre por recuperarlo. ¿Solo quiere consultar un anticipo? Pida a la oficina por escrito las condiciones, el monto acreditado o a devolver y la fecha." : "Suspect fraud? Use your usual banking or payment app or the number on your card now. Contact the account provider if you shared a code. Keep the case number. Recovery is uncertain. Avoid anyone asking for a fee to get your money back. Just checking a deposit? Ask the office for the terms, credit or refund and timing in writing."
        case .sentRequest: spanish ? "Es posible que me hayan estafado. ¿Pueden proteger mi cuenta y detener o revertir el pago? ¿Qué debo hacer ahora?" : "I may have been scammed. Can you secure my account and stop or reverse the payment? What should I do next?"
        case .pickup: spanish ? "No llegaron a recoger mis cosas" : "My movers haven’t arrived"
        case .pickupAction: spanish ? "Revise el horario acordado. Mantenga sus cosas bajo su cuidado. Llame al número de la empresa que buscó por su cuenta. Si contrató a un intermediario, consulte también al transportista. Un retraso por sí solo no demuestra fraude." : "Check the agreed pickup window. Keep your things with you. Call the mover at a number you found independently. If you used a broker, check with the carrier too. A delay alone doesn’t prove fraud."
        case .pickupRequest: spanish ? "Espero que recojan mis cosas. ¿Qué empresa y qué equipo vendrán? ¿Cuándo podrán empezar? Envíenme por escrito el aviso de retraso y el nuevo horario de recogida." : "I’m waiting for pickup. Which company and crew are assigned? When can they start? Please send the delay notice and the new pickup window in writing."
        case .ask: spanish ? "Puede decir" : "Words you can use"
        case .askOffice: spanish ? "Pregunte a la empresa" : "Ask the office"
        case .askProvider: spanish ? "Si sospecha una estafa, pregunte a su banco o proveedor" : "If you suspect fraud, ask your provider"
        case .show: spanish ? "Para mostrar en inglés" : "For English-speaking staff"
        case .keep: spanish ? "Pruebas que conviene guardar" : "Evidence to keep"
        case .details: spanish ? "Cuando esté a salvo, anote la hora, el lugar, la empresa y las marcas del camión." : "When safe, note the time, place, company and truck markings."
        case .agreement: spanish ? "Presupuesto escrito, cambios, inventario y documento de transporte (bill of lading)." : "Written estimate, changes, inventory and bill of lading."
        case .payment: spanish ? "Monto exigido y pruebas de todo pago hecho u ofrecido. Distinga los tres." : "Amount demanded and proof of payment made or offered. Keep the three separate."
        case .refusal: spanish ? "Mensajes sobre la entrega o la ubicación, incluso negativas después del pago." : "Messages about delivery or location, including refusals after payment."
        case .history: spanish ? "Cada contacto, lo que pidió, la respuesta y los números de caso." : "Each contact, what you asked for, the answer and any case number."
        case .talk: spanish ? "Al llamar a la agencia" : "Calling an agency"
        case .call: spanish ? "Necesito ayuda con una mudanza de ___ a ___. Pasó lo siguiente ___. ¿Qué puedo hacer ahora y qué plazos hay?" : "I need help with a household move from ___ to ___. Here’s what happened ___. What can I do next and what deadlines apply?"
        case .incidentDay: spanish ? "Diga cuándo y dónde ocurrió. Aclare si la fecha es aproximada. Puede ser distinta del día en que tomó nota." : "Say when and where it happened. If the date is approximate, say so. The day you made a note may be different."
        case .waFacts: spanish ? "Para la UTC de Washington, prepare el nombre de la empresa, lo que ya intentó y sus preguntas. Dé su nombre, dirección del servicio, teléfono y número de cuenta, si lo tiene, directamente a la agencia." : "For Washington UTC, have the company name, steps you tried and questions handy. Give your name, service address, phone and any account number directly to the agency."
        case .billNumber: spanish ? "En las mudanzas, la FMCSA exige el número del documento de transporte (bill of lading) para la categoría de bienes retenidos. Otras quejas no requieren ese número. Pregunte cuál corresponde." : "For household moves, FMCSA requires the bill of lading number for its hostage goods category. Other complaint types don’t require that number. Ask which fits."
        case .nextContact: spanish ? "Pida un número de referencia y pregunte cómo entregar documentos y cuándo volver a consultar." : "Ask for a reference number, how to provide records and when to follow up."
        case .interpret: spanish ? "I need a Spanish interpreter, please." : "I need an interpreter. I speak ___."
        case .missing: spanish ? "¿Le falta un documento? Pregunte qué tipo de queja puede presentar y qué más puede aportar. Si hay pérdidas o daños, pregunte también al transportista cómo y cuándo reclamar por escrito. La queja ante la agencia es un trámite aparte." : "Missing a document? Ask which complaint category fits and what else you can provide. For loss or damage, also ask the carrier how and when to make a written claim. An agency complaint is separate."
        case .online: spanish ? "Páginas oficiales · requieren conexión" : "Official pages · internet needed"
        case .waHelp: spanish ? "Quejas ante la UTC de Washington" : "Washington UTC complaints"
        case .federalHelp: spanish ? "Quejas ante la FMCSA" : "FMCSA complaint center"
        case .federalRefusal: spanish ? "Pruebas que pide la FMCSA si retienen sus bienes" : "FMCSA evidence for withheld goods"
        case .federalFAQ: spanish ? "Horarios y preguntas de la FMCSA" : "FMCSA hours and questions"
        case .recover: spanish ? "Pasos de la FTC tras una estafa" : "FTC steps after a scam"
        case .cityEmergency: spanish ? "Guía del 911 de Seattle" : "Seattle 911 guidance"
        case .privacy: spanish ? "Esta guía no llama, paga ni presenta quejas o reclamos por usted. Toque un número para abrir el teléfono. Los enlaces abren sitios oficiales." : "This guide makes no call, payment, report or claim for you. Choose a number to open your phone app. Links open official sites."
        case .paper: spanish ? "Hojas en blanco (PDF)" : "Blank worksheets (PDF)"
        case .print: spanish ? "Imprimir esta guía" : "Print this guide"
        case .more: spanish ? "Anotar una retención, revisar la factura o registrar un cobro (en inglés)" : "Log a hold, check a bill or record a request"
        case .returnToWork: spanish ? "Volver al borrador" : "Return to my draft"
        case .close: spanish ? "Listo" : "Done"
        case .external: spanish ? "se abre en otra pestaña" : "opens in a new tab"
        case .offline: spanish ? "Para preparar un plan, abra el archivo en un navegador con JavaScript activado. Los teléfonos y las hojas de trabajo están disponibles sin conexión." : "To make a plan, open this file in a browser with JavaScript enabled. The contacts and worksheets below work offline."
        }
    }

    public static let washington = "1-888-333-9882"
    public static let interstate = "1-888-368-7238"
    public static let evidence: [Phrase] = [.details, .agreement, .payment, .refusal, .history]
    public static let topics: [Phrase] = [.held, .higher, .crew, .pressure, .sent, .pickup]

    public func response(_ topic: Phrase) -> (action: Phrase, request: Phrase, recipient: Phrase)? {
        switch topic {
        case .held: (.heldAction, .heldRequest, .ask)
        case .higher: (.higherAction, .higherRequest, .ask)
        case .crew: (.crewAction, .crewRequest, .askOffice)
        case .pressure: (.pressureAction, .pressureRequest, .askOffice)
        case .sent: (.sentAction, .sentRequest, .askProvider)
        case .pickup: (.pickupAction, .pickupRequest, .askOffice)
        default: nil
        }
    }

    public func site(_ key: Phrase) -> URL? {
        switch key {
        case .waHelp: URL(string: "https://www.utc.wa.gov/FileComplaint")
        case .federalHelp: URL(string: "https://complaint.fmcsa.dot.gov/")
        case .federalRefusal: URL(string: "https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/what-information-required-submit-household-goods-hhg-hostage")
        case .federalFAQ: URL(string: "https://www.fmcsa.dot.gov/protect-your-move/faq")
        case .recover: URL(string: spanish ? "https://consumidor.ftc.gov/articulos/que-hacer-si-lo-estafaron" : "https://consumer.ftc.gov/articles/what-do-if-you-were-scammed")
        case .cityEmergency: URL(string: "https://www.seattle.gov/care/9-1-1-communications-center/what-to-tell-9-1-1")
        default: nil
        }
    }
}
