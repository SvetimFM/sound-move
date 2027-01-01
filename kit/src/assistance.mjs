// Fixed public contacts and text. No move, location or private data enters
// this guide. See docs/architecture/help-at-the-truck.md for official sources.
export const phones = { washington: "1-888-333-9882", interstate: "1-888-368-7238" };
export const sites = {
  waHelp: "https://www.utc.wa.gov/FileComplaint",
  federalHelp: "https://complaint.fmcsa.dot.gov/",
  federalRefusal:
    "https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/what-information-required-submit-household-goods-hhg-hostage",
  federalFAQ: "https://www.fmcsa.dot.gov/protect-your-move/faq",
  recover: "https://consumer.ftc.gov/articles/what-do-if-you-were-scammed",
  recoverES: "https://consumidor.ftc.gov/articulos/que-hacer-si-lo-estafaron",
  cityEmergency: "https://www.seattle.gov/care/9-1-1-communications-center/what-to-tell-9-1-1",
};
export const topics = ["held", "higher", "crew", "pressure", "sent", "pickup"];
export const evidence = ["details", "agreement", "payment", "refusal", "history"];
export const words = {
  tools: ["Checks and calculators", "Consultas y cálculos (en inglés)"],
  saved: [
    "Review this move or log a problem",
    "Revisar mi mudanza o anotar un problema (en inglés)",
  ],
  savedExplanation: [
    "This opens the details of your current move. For privacy, keep them out of view of others.",
    "Se mostrarán los datos de su mudanza. Evite que otras personas los vean.",
  ],
  chosen: [
    "For the route on file · confirm the whole trip",
    "Según la ruta guardada · confirme todo el viaje",
  ],
  start: ["Goods held or price changed?", "¿Retienen sus cosas o cambió el precio?"],
  compact: ["Help at the truck", "Ayuda con la mudanza"],
  entryES: ["Help in Spanish", "Ayuda en español"],
  spanish: ["Español", "Español"],
  english: ["English", "English"],
  danger: [
    "In immediate danger in the US? Get to safety and call 911.",
    "¿Peligro inmediato en EE. UU.? Póngase a salvo y llame al 911.",
  ],
  emergency: ["How to ask for an interpreter in Seattle", "Cómo pedir un intérprete en Seattle"],
  language: [
    "Tell 911 your location. Say the emergency and your language in English. For example, for police help in Spanish, say “Police. Spanish.” Stay on the line if safe.",
    "Indique su ubicación al 911. Diga en inglés el tipo de emergencia y el idioma. Por ejemplo, si necesita policía e intérprete de español, diga “Police. Spanish.” Si es seguro, siga en la línea.",
  ],
  carrier: [
    "For a household mover, use the whole trip.",
    "Si contrató una mudanza, cuente todo el viaje.",
  ],
  washington: ["Within Washington", "Dentro de Washington"],
  interstate: ["Between US states", "Entre estados de EE. UU."],
  waName: ["Washington UTC", "UTC de Washington"],
  federalName: ["FMCSA", "FMCSA"],
  waHours: ["Mon, Wed, Fri · Pacific time", "Lun, mié, vie · hora del Pacífico"],
  waClock: ["9 am–12:30 pm and 1:30–4 pm", "9:00–12:30 y 13:30–16:00"],
  waClosed: [
    "The UTC complaint line closes Tuesdays and Thursdays. If safe, try the company’s supervisor first.",
    "La línea de quejas de la UTC cierra martes y jueves. Si es seguro, hable primero con un supervisor de la empresa.",
  ],
  federalHours: ["Mon–Fri · Eastern time", "Lun a vie · hora del Este"],
  federalClock: ["8 am–8 pm", "8:00–20:00"],
  posted: [
    "Published hours can change. If the line is closed, keep a dated note and use the online complaint option when connected.",
    "Los horarios pueden cambiar. Si la línea está cerrada, anote lo ocurrido con la fecha y use el formulario de quejas cuando tenga conexión.",
  ],
  limits: ["Unsure which line fits?", "¿No sabe a quién llamar?"],
  route: [
    "A local leg can be part of an interstate shipment. Ask the agency about the whole trip. Within another state, ask its transportation or consumer office. For rental, storage or labor only, check with that provider.",
    "Un tramo local puede ser parte de una mudanza entre estados. Consulte a la agencia sobre todo el viaje. Dentro de otro estado, consulte a su oficina de transporte o del consumidor. Si solo alquiló un vehículo, almacenó bienes o contrató ayuda, consulte al proveedor.",
  ],
  issue: ["What happened?", "¿Qué pasó?"],
  held: ["They won’t release my things", "No me entregan mis cosas"],
  heldAction: [
    "If safe, ask for a written answer. Save any refusal to deliver or give a location. Keep proof of payment you made or offered.",
    "Si es seguro, pida una respuesta por escrito. Guarde las negativas a entregar sus bienes o indicar dónde están. Conserve pruebas del pago hecho u ofrecido.",
  ],
  heldRequest: [
    "Where are my belongings? Please send me the written reason for the hold, the amount and conditions for release, and a supervisor’s number.",
    "¿Dónde están mis pertenencias? Por favor, indique por escrito el motivo de la retención, el monto y las condiciones de entrega y el teléfono de un supervisor.",
  ],
  higher: ["The price went up", "Subió el precio"],
  higherAction: [
    "If safe, ask for a pause. Keep the original estimate and every revision. Note what’s loaded. Don’t sign a blank or mostly blank form or sign under pressure.",
    "Si es seguro, pida una pausa. Guarde el presupuesto original y cada cambio. Anote qué han cargado. No firme en blanco, casi en blanco ni bajo presión.",
  ],
  higherRequest: [
    "Please list each change, rate, quantity, payment credited and the approval you relied on. What is the total, and how much are you asking for now? I’m asking for information only.",
    "Por favor, detalle cada cambio, tarifa, cantidad, pago acreditado y autorización en que se basó. ¿Cuál es el total y cuánto pide ahora? Solo solicito información.",
  ],
  crew: ["I don’t recognize the crew", "No reconozco al equipo"],
  crewAction: [
    "If safe, pause the handoff. Find the mover’s office independently and call it. A broker may have arranged a different carrier.",
    "Si es seguro, haga una pausa antes de entregar sus bienes. Busque por su cuenta el teléfono de la empresa y llame. Un intermediario pudo contratar a otro transportista.",
  ],
  crewRequest: [
    "Which carrier has my shipment? Please confirm its legal name, registration, truck, crew and the name of the company to be paid.",
    "¿Qué transportista está a cargo de mi mudanza? Confirme su nombre legal, registro, camión, equipo y el nombre de la empresa que recibirá el pago.",
  ],
  pressure: ["They want money or a code now", "Me exigen dinero o un código"],
  pressureAction: [
    "Pause the transfer. Never share a sign-in or bank verification code. Avoid links, QR codes and callback numbers in the request. Call the office at a number you found independently.",
    "Detenga la transferencia. Nunca comparta códigos de acceso o verificación bancaria. Evite los enlaces, códigos QR y teléfonos del mensaje. Llame a la empresa a un número que haya buscado por su cuenta.",
  ],
  pressureRequest: [
    "Did your office request this? Please confirm the payee, method, amount and receipt in writing.",
    "¿Su oficina hizo esta solicitud? Confirme por escrito quién recibe el dinero, cómo se paga, el monto y el recibo.",
  ],
  sent: ["I sent money or shared a code", "Envié dinero o compartí un código"],
  sentAction: [
    "Suspect fraud? Use your usual banking or payment app or the number on your card now. Contact the account provider if you shared a code. Keep the case number. Recovery is uncertain. Avoid anyone asking for a fee to get your money back. Just checking a deposit? Ask the office for the terms, credit or refund and timing in writing.",
    "¿Sospecha una estafa? Use ahora su aplicación habitual de banco o pagos, o llame al número de su tarjeta. Si dio un código, contacte al proveedor de la cuenta. Guarde el número de caso. Puede que no recupere su dinero. Desconfíe de quien cobre por recuperarlo. ¿Solo quiere consultar un anticipo? Pida a la oficina por escrito las condiciones, el monto acreditado o a devolver y la fecha.",
  ],
  sentRequest: [
    "I may have been scammed. Can you secure my account and stop or reverse the payment? What should I do next?",
    "Es posible que me hayan estafado. ¿Pueden proteger mi cuenta y detener o revertir el pago? ¿Qué debo hacer ahora?",
  ],
  pickup: ["My movers haven’t arrived", "No llegaron a recoger mis cosas"],
  pickupAction: [
    "Check the agreed pickup window. Keep your things with you. Call the mover at a number you found independently. If you used a broker, check with the carrier too. A delay alone doesn’t prove fraud.",
    "Revise el horario acordado. Mantenga sus cosas bajo su cuidado. Llame al número de la empresa que buscó por su cuenta. Si contrató a un intermediario, consulte también al transportista. Un retraso por sí solo no demuestra fraude.",
  ],
  pickupRequest: [
    "I’m waiting for pickup. Which company and crew are assigned? When can they start? Please send the delay notice and the new pickup window in writing.",
    "Espero que recojan mis cosas. ¿Qué empresa y qué equipo vendrán? ¿Cuándo podrán empezar? Envíenme por escrito el aviso de retraso y el nuevo horario de recogida.",
  ],
  ask: ["Words you can use", "Puede decir"],
  askOffice: ["Ask the office", "Pregunte a la empresa"],
  askProvider: [
    "If you suspect fraud, ask your provider",
    "Si sospecha una estafa, pregunte a su banco o proveedor",
  ],
  show: ["For English-speaking staff", "Para mostrar en inglés"],
  keep: ["Evidence to keep", "Pruebas que conviene guardar"],
  details: [
    "When safe, note the time, place, company and truck markings.",
    "Cuando esté a salvo, anote la hora, el lugar, la empresa y las marcas del camión.",
  ],
  agreement: [
    "Written estimate, changes, inventory and bill of lading.",
    "Presupuesto escrito, cambios, inventario y documento de transporte (bill of lading).",
  ],
  payment: [
    "Amount demanded and proof of payment made or offered. Keep the three separate.",
    "Monto exigido y pruebas de todo pago hecho u ofrecido. Distinga los tres.",
  ],
  refusal: [
    "Messages about delivery or location, including refusals after payment.",
    "Mensajes sobre la entrega o la ubicación, incluso negativas después del pago.",
  ],
  history: [
    "Each contact, what you asked for, the answer and any case number.",
    "Cada contacto, lo que pidió, la respuesta y los números de caso.",
  ],
  talk: ["Calling an agency", "Al llamar a la agencia"],
  call: [
    "I need help with a household move from ___ to ___. Here’s what happened ___. What can I do next and what deadlines apply?",
    "Necesito ayuda con una mudanza de ___ a ___. Pasó lo siguiente ___. ¿Qué puedo hacer ahora y qué plazos hay?",
  ],
  incidentDay: [
    "Say when and where it happened. If the date is approximate, say so. The day you made a note may be different.",
    "Diga cuándo y dónde ocurrió. Aclare si la fecha es aproximada. Puede ser distinta del día en que tomó nota.",
  ],
  waFacts: [
    "For Washington UTC, have the company name, steps you tried and questions handy. Give your name, service address, phone and any account number directly to the agency.",
    "Para la UTC de Washington, prepare el nombre de la empresa, lo que ya intentó y sus preguntas. Dé su nombre, dirección del servicio, teléfono y número de cuenta, si lo tiene, directamente a la agencia.",
  ],
  billNumber: [
    "For household moves, FMCSA requires the bill of lading number for its hostage goods category. Other complaint types don’t require that number. Ask which fits.",
    "En las mudanzas, la FMCSA exige el número del documento de transporte (bill of lading) para la categoría de bienes retenidos. Otras quejas no requieren ese número. Pregunte cuál corresponde.",
  ],
  nextContact: [
    "Ask for a reference number, how to provide records and when to follow up.",
    "Pida un número de referencia y pregunte cómo entregar documentos y cuándo volver a consultar.",
  ],
  interpret: ["I need an interpreter. I speak ___.", "I need a Spanish interpreter, please."],
  missing: [
    "Missing a document? Ask which complaint category fits and what else you can provide. For loss or damage, also ask the carrier how and when to make a written claim. An agency complaint is separate.",
    "¿Le falta un documento? Pregunte qué tipo de queja puede presentar y qué más puede aportar. Si hay pérdidas o daños, pregunte también al transportista cómo y cuándo reclamar por escrito. La queja ante la agencia es un trámite aparte.",
  ],
  online: ["Official pages · internet needed", "Páginas oficiales · requieren conexión"],
  waHelp: ["Washington UTC complaints", "Quejas ante la UTC de Washington"],
  federalHelp: ["FMCSA complaint center", "Quejas ante la FMCSA"],
  federalRefusal: [
    "FMCSA evidence for withheld goods",
    "Pruebas que pide la FMCSA si retienen sus bienes",
  ],
  federalFAQ: ["FMCSA hours and questions", "Horarios y preguntas de la FMCSA"],
  recover: ["FTC steps after a scam", "Pasos de la FTC tras una estafa"],
  cityEmergency: ["Seattle 911 guidance", "Guía del 911 de Seattle"],
  privacy: [
    "This guide makes no call, payment, report or claim for you. Choose a number to open your phone app. Links open official sites.",
    "Esta guía no llama, paga ni presenta quejas o reclamos por usted. Toque un número para abrir el teléfono. Los enlaces abren sitios oficiales.",
  ],
  paper: ["Blank worksheets (PDF)", "Hojas en blanco (PDF)"],
  print: ["Print this guide", "Imprimir esta guía"],
  more: [
    "Log a hold, check a bill or record a request",
    "Anotar una retención, revisar la factura o registrar un cobro (en inglés)",
  ],
  returnToWork: ["Return to my draft", "Volver al borrador"],
  close: ["Done", "Listo"],
  external: ["opens in a new tab", "se abre en otra pestaña"],
  offline: [
    "To make a plan, open this file in a browser with JavaScript enabled. The contacts and worksheets below work offline.",
    "Para preparar un plan, abra el archivo en un navegador con JavaScript activado. Los teléfonos y las hojas de trabajo están disponibles sin conexión.",
  ],
};
