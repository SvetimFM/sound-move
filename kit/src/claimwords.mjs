// Shared with the phone by kit/make-claim.mjs. Times are guidance to
// check with the carrier. A booking is never treated as actual delivery.
export const links = {
  waRule: "https://app.leg.wa.gov/WAC/default.aspx?cite=480-15-800",
  waReply: "https://app.leg.wa.gov/WAC/default.aspx?cite=480-15-810",
  waGuide: "https://www.utc.wa.gov/MovingGuide",
  fedGuide: "https://www.fmcsa.dot.gov/protect-your-move/what-if-problems",
  fedRule:
    "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.3",
  fedAck:
    "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.5",
  fedInvestigation:
    "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.7",
  fedReply:
    "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.9",
};
export const words = {
  proof: ["Supporting documents", "Documentación de respaldo"],
  optionalProof: ["Choose evidence", "Elegir comprobantes"],
  proofHelp: [
    "The letter stands on its own. To prepare a PDF, choose only the photos and pages this carrier needs. A page includes everything visible on it. Check for other people’s details, codes and payment information.",
    "La carta se puede usar por sí sola. Para preparar un PDF, elige solo las fotos y páginas que necesita este transportista. Se incluye todo lo visible en cada página. Busca datos de otras personas, códigos e información de pago.",
  ],
  proofLimits: [
    "Up to 6 photos and 12 document pages, 15 attachments in all. Check the carrier’s own limits.",
    "Hasta 6 fotos y 12 páginas de documentos, con un máximo de 15 adjuntos. Consulta los límites del transportista.",
  ],
  photoChoices: ["Photos of selected losses", "Fotos de las pérdidas seleccionadas"],
  papers: ["Documents for this move", "Documentos de esta mudanza"],
  paperName: ["Document", "Documento"],
  pageName: ["Page", "Página"],
  attachment: ["Attachment", "Adjunto"],
  attachments: ["Selected attachments", "Adjuntos seleccionados"],
  photo: ["Photo", "Foto"],
  beforeLoading: ["Before loading", "Antes de la carga"],
  atPickup: ["At pickup", "Al recoger"],
  atDelivery: ["At delivery", "Al entregar"],
  claimProperty: ["Property", "Bien"],
  inspect: ["Review page", "Revisar página"],
  selectedPage: ["Include this page", "Incluir esta página"],
  selectPhoto: ["Include this photo", "Incluir esta foto"],
  proofDuplicate: [
    "These attachments appear to repeat the same evidence. Choose each photo or document page only once.",
    "Estos adjuntos parecen repetir la misma prueba. Elige cada foto o página una sola vez.",
  ],
  proofFailure: [
    "An attachment could not be verified or opened. Check its original or remove it. The letter is still here.",
    "No se pudo verificar o abrir un adjunto. Revisa el original o quítalo. La carta sigue aquí.",
  ],
  proofBlocked: [
    "A selected page may show an access code. Remove the page and check the original.",
    "Una página que elegiste puede mostrar un código de acceso. Quita la página y revisa el original.",
  ],
  tooBig: [
    "This packet exceeds the size limit. Try fewer attachments or keep the letter as text.",
    "Este archivo supera el tamaño permitido. Usa menos adjuntos o conserva el texto de la carta.",
  ],
  clearProof: ["Remove all attachments", "Quitar todos los adjuntos"],
  forPacket: [
    "The PDF adds the selected evidence after the letter. A text copy includes only the letter.",
    "El PDF agrega los comprobantes seleccionados después de la carta. La copia de texto solo incluye la carta.",
  ],
  makePacket: ["Preview PDF", "Vista previa del PDF"],
  packet: ["Letter and evidence", "Carta y comprobantes"],
  textOnly: ["Share text only", "Compartir solo el texto"],
  shareFile: ["Share PDF", "Compartir PDF"],
  readEvery: [
    "I checked every page and its visible details. I want to share this PDF.",
    "Revisé cada página y los datos visibles. Quiero compartir este PDF.",
  ],
  privacyPaper: [
    "Choose the recipient yourself. Apps or people you choose may keep a copy.",
    "Elige personalmente al destinatario. Las personas o aplicaciones que elijas pueden guardar una copia.",
  ],
  noEvidence: [
    "No eligible attachments for these lines. Keep your originals and supply them separately.",
    "No hay comprobantes disponibles para estos renglones. Conserva los originales y entrégalos aparte.",
  ],
  temporaryClaim: ["Temporary letter", "Carta temporal"],
  goBack: ["Back to the letter", "Volver a la carta"],
  missingStore: [
    "This move is unavailable. Reopen it to check the current reports.",
    "Esta mudanza no está disponible. Vuelve a abrirla para revisar los informes actuales.",
  ],
  viewing: ["Loading preview…", "Cargando vista previa…"],
  noPacket: [
    "Could not prepare the complete PDF. The letter is still here. Check the attachments or use text only.",
    "No se pudo preparar el PDF completo. La carta sigue aquí. Revisa los adjuntos o usa solo el texto.",
  ],
  needsCheck: [
    "Review the changed letter again before sharing.",
    "Revisa la carta modificada antes de compartirla.",
  ],
  selectedProof: ["In the PDF", "En el PDF"],
  allRecords: ["Other open reports", "Otros informes abiertos"],
  firstChoice: ["Report you opened", "Informe que abriste"],
  chooseReport: ["Consider for a claim", "Revisar para un reclamo"],
  replacePaper: ["Select pages", "Elegir páginas"],
  pageNext: ["Next page", "Página siguiente"],
  pageBack: ["Previous page", "Página anterior"],
  doneProof: ["Done", "Listo"],
  firstPage: ["Go to page", "Ir a la página"],
  pageRange: ["Choose a page in this document.", "Elige una página de este documento."],
  sourceDocument: ["Linked document", "Documento vinculado"],
  carrierForm: [
    "Check whether the mover requires its own form.",
    "Pregunta si la empresa exige su propio formulario.",
  ],
  reports: ["Your current reports", "Tus informes actuales"],
  optional: ["Optional", "Opcional"],
  letterHelp: [
    "One letter can cover several reports. If your shipment is being held, open the urgent help separately.",
    "Una carta puede incluir varios informes. Si retienen tu envío, consulta también la ayuda urgente.",
  ],
  manualHelp: [
    "Start a line without importing a report. This won’t create a new delivery record.",
    "Agrega un renglón sin importar un informe. No se creará un registro de entrega.",
  ],
  guide: ["How to file", "Cómo reclamar"],
  property: ["Losses", "Pérdidas"],
  dollars: ["Amount for the whole line", "Monto por todo el renglón"],
  noSelection: ["No reports selected", "No hay informes seleccionados"],
  selection: ["Included in this letter", "Incluidos en esta carta"],
  recorded: ["Recorded request", "Monto reclamado registrado"],
  carrierDiff: ["Check the carrier names", "Verifica los nombres del transportista"],
  carrierOnLetter: ["Carrier on this letter", "Transportista de esta carta"],
  carrierWhy: [
    "A name differs from a report. Check your transport papers and call a verified office before making a copy. If needed, go back to change the letter or leave the report out.",
    "Un nombre no coincide con el informe. Verifica los documentos de transporte y llama a una oficina verificada antes de hacer una copia. Si hace falta, vuelve atrás para cambiar la carta o quitar el informe.",
  ],
  carrierCheck: [
    "I checked the difference and confirmed who should receive this claim.",
    "Verifiqué la diferencia y confirmé quién debe recibir este reclamo.",
  ],
  carrierNote: ["Carrier listed on the report", "Transportista indicado en el informe"],
  chooseService: ["Choose a service", "Elige un servicio"],
  switchHelp: [
    "Changing the language keeps your entries. The reviewed text is regenerated.",
    "Cambiar de idioma conserva tus datos. El texto de la carta se genera de nuevo.",
  ],
  letterTitle: ["Loss or damage claim", "Reclamo por pérdida o daño"],
  letterShort: ["Loss claim", "Reclamo"],
  claimLine: ["Property for this claim", "Bienes de este reclamo"],
  dropChanges: ["Discard the edits on this line?", "¿Descartar los cambios de este renglón?"],
  stopEdit: ["Cancel edit", "Cancelar cambios"],
  printPrivacy: [
    "Turn off print headers and footers to hide the file path. Check the pages before sharing. A shared computer may keep copies.",
    "Desactiva los encabezados y pies al imprimir para ocultar la ruta del archivo. Revisa las páginas antes de compartirlas. Un equipo compartido puede guardar copias.",
  ],
  printFailed: [
    "Printing isn’t available here. Try copying the letter.",
    "No se puede imprimir aquí. Intenta copiar la carta.",
  ],
  noPreview: [
    "Private worksheet. Review the letter and confirm each choice before printing.",
    "Borrador privado. Revisa la carta y confirma cada opción antes de imprimir.",
  ],
  shortRequest: ["Ask about one report", "Preguntar por un informe"],
  oneLetter: ["One letter per shipment", "Una carta por envío"],
  sameLoss: [
    "Use each loss once, even if a box and the items inside it both have reports.",
    "Incluye cada pérdida una sola vez, aunque la caja y su contenido tengan informes distintos.",
  ],
  noAuto: ["Nothing has been added automatically.", "No se añadió nada automáticamente."],
  sourceLocal: ["For your reference here only", "Solo como referencia aquí"],
  discardRow: ["Remove this line?", "¿Quitar este renglón?"],
  notTouched: [
    "Only the letter changes. No report will be removed.",
    "Solo cambia la carta. No se elimina ningún informe.",
  ],
  editRow: ["Edit this line", "Editar este renglón"],
  saveRow: ["Keep in letter", "Agregar a la carta"],
  updatedRow: ["Keep changes", "Guardar cambios"],
  progress: ["Step", "Paso"],
  summary: ["Check your list", "Revisa tu lista"],
  confirm: ["Confirm before copying", "Confirma antes de copiar"],
  whatChanged: [
    "Your review is out of date. The copy has been withheld.",
    "La revisión ya no está vigente. Se bloqueó la copia.",
  ],
  start: ["Prepare a loss or damage claim", "Preparar un reclamo por pérdida o daño"],
  intro: [
    "Write one letter for a single shipment. Choose the losses and set the amount for each. You decide what to send.",
    "Prepara una carta para un solo envío. Elige las pérdidas e indica cuánto reclamas por cada una. Tú decides qué enviar.",
  ],
  temporary: [
    "This worksheet lasts until you close it. Keep a copy before leaving. The original move records stay as they are.",
    "Esta hoja se borra al cerrarla. Guarda una copia antes de salir. Los registros de la mudanza quedan intactos.",
  ],
  noFiling: [
    "Homer never files or sends a claim. A delivery note, a request for information or a complaint to a regulator may leave the written claim outstanding.",
    "Homer no presenta ni envía reclamos. Aunque hayas anotado el daño, pedido información o presentado una queja ante un regulador, puede que aún debas presentar el reclamo por escrito.",
  ],
  contact: [
    "Contact the carrier promptly using a number you verify independently. Check who transported the goods, the claim form, where to send it, accepted languages and the deadline. A broker may only have arranged the move.",
    "Comunícate cuanto antes con el transportista por un número que verifiques por tu cuenta. Confirma quién realizó el traslado, el formulario, dónde enviarlo, los idiomas aceptados y el plazo. Un intermediario puede haberse limitado a organizar la mudanza.",
  ],
  service: ["Which service carried the shipment?", "¿Qué servicio trasladó los bienes?"],
  washington: ["Mover within Washington", "Mudanza dentro de Washington"],
  interstate: ["Mover between US states", "Mudanza entre estados de EE. UU."],
  other: ["Another route or unsure", "Otra ruta o no lo sé"],
  selfMove: ["Rental, container or other help", "Alquiler, contenedor u otra ayuda"],
  waTime: [
    "For a covered Washington move, file a written claim with the mover within nine months of actual delivery. For nondelivery, WAC 480-15-800 uses the originally scheduled delivery date. Confirm disputed dates and partial deliveries with UTC right away.",
    "En una mudanza cubierta en Washington, presenta el reclamo por escrito a la empresa dentro de los nueve meses desde la entrega real. Si no se entregó nada, el WAC 480-15-800 usa la fecha original prevista. Consulta de inmediato a la UTC sobre fechas en disputa o entregas parciales.",
  ],
  waProof: [
    "Identify the property and include a copy of the bill of lading. Washington requires payment of proper moving charges before filing. An extra demand alone does not establish what is due. Ask UTC promptly about any dispute.",
    "Identifica los bienes y adjunta una copia de la carta de porte. Washington exige pagar los cargos procedentes de la mudanza antes de reclamar. Una exigencia de dinero extra por sí sola no demuestra una deuda. Consulta pronto a la UTC si hay una disputa.",
  ],
  waAfter: [
    "Washington requires written acknowledgement within 10 business days and payment, refusal or a compromise offer within 90 days. If still unresolved, check for written reasons or a final offer every 30 days.",
    "Washington exige acuse de recibo escrito en 10 días hábiles y pago, rechazo u oferta de acuerdo en 90 días. Si sigue pendiente, comprueba que recibas por escrito los motivos o una oferta final cada 30 días.",
  ],
  fedTime: [
    "For a covered interstate move, FMCSA advises filing a written claim with the mover within nine months of delivery. Check the contract. If delivery was partial, late or never happened, ask about the deadline immediately.",
    "Para una mudanza interestatal cubierta, la FMCSA indica presentar el reclamo por escrito al transportista dentro de los nueve meses desde la entrega. Revisa el contrato. Si la entrega fue parcial, tardía o nunca ocurrió, consulta el plazo de inmediato.",
  ],
  fedProof: [
    "Identify the shipment, state that you hold the carrier responsible and request a specific or calculable sum. Arrange access to supporting records. A damage notation alone is insufficient.",
    "Identifica el envío, indica que responsabilizas al transportista y pide una suma específica o calculable. Facilita la revisión de los comprobantes. Una anotación de daños por sí sola no basta.",
  ],
  fedAfter: [
    "For a proper federal claim, expect written acknowledgement within 30 days unless already paid or declined in writing. Check for a decision or firm offer within 120 days of receipt. If pending, ask for a written update then and every 60 days after that.",
    "Para un reclamo federal válido, espera un acuse escrito en 30 días salvo pago o rechazo escrito previo. Comprueba si hay decisión u oferta firme en 120 días desde la recepción. Si sigue pendiente, pide información por escrito en ese momento y cada 60 días después.",
  ],
  otherTime: [
    "Check the requirements and deadline for the entire trip with the carrier and the transport regulator. A local pickup can be part of a longer shipment.",
    "Consulta los requisitos y el plazo para todo el trayecto con el transportista y el regulador. Una recogida local puede formar parte de un envío más largo.",
  ],
  selfTime: [
    "Check the rental, storage, container or insurance agreement directly. Identify who handled the property. Use this letter only if a carrier claim fits your situation.",
    "Consulta el contrato de alquiler, almacenamiento, contenedor o seguro. Identifica quién manipuló los bienes. Usa esta carta solo si corresponde reclamar a un transportista.",
  ],
  preserve: [
    "Photograph the damage. Keep the goods and packaging for inspection, the inventory, transport papers, receipts and proof of value. Check before repairing or discarding anything.",
    "Fotografía los daños. Conserva los bienes y el embalaje para la inspección, el inventario, los documentos de transporte, los recibos y las pruebas de valor. Consulta antes de reparar o desechar algo.",
  ],
  sources: ["Check the official guidance", "Consulta las fuentes oficiales"],
  waRule: ["Washington filing rules · WAC 480-15-800", "Reglas de Washington · WAC 480-15-800"],
  waReply: ["Washington responses · WAC 480-15-810", "Respuestas en Washington · WAC 480-15-810"],
  waGuide: ["UTC moving guide", "Guía de mudanzas de la UTC"],
  fedGuide: ["FMCSA claim guidance", "Guía de reclamos de la FMCSA"],
  fedRule: ["Filing · 49 CFR 370.3", "Presentación · 49 CFR 370.3"],
  fedAck: ["Receipt · 49 CFR 370.5", "Recepción · 49 CFR 370.5"],
  fedInvestigation: ["Investigation · 49 CFR 370.7", "Investigación · 49 CFR 370.7"],
  fedReply: ["Responses · 49 CFR 370.9", "Respuestas · 49 CFR 370.9"],
  shipment: ["Your shipment", "Tu envío"],
  to: ["Carrier’s legal name", "Nombre legal del transportista"],
  from: ["Claimant’s name", "Nombre de quien reclama"],
  reference: ["Bill of lading or shipment number", "Número de carta de porte o de envío"],
  date: ["Letter date", "Fecha de la carta"],
  dateHelp: [
    "Use the date you intend to put on the letter. This does not record delivery or filing.",
    "Usa la fecha que quieras indicar en la carta. Esto no registra la entrega ni la presentación.",
  ],
  instructions: [
    "Use the carrier and shipment number from your paperwork. Enter only the number or reference. Add any signature and reply details separately using the carrier’s own instructions.",
    "Usa el transportista y el número de envío de tus documentos. Escribe solo el número o la referencia. Añade la firma y los datos de respuesta por separado según las instrucciones del transportista.",
  ],
  noSecrets: [
    "Keep addresses, contacts, links, payment instructions and access codes out. Check every field for private details.",
    "No incluyas direcciones, contactos, enlaces, instrucciones de pago ni códigos de acceso. Revisa que no haya datos privados.",
  ],
  choose: ["Choose the affected property", "Elige los bienes afectados"],
  manual: ["Add an item or group", "Agregar un artículo o grupo"],
  use: ["Include this report", "Incluir este informe"],
  remove: ["Remove from letter", "Quitar de la carta"],
  sourceName: ["Use this inventory name", "Usar este nombre del inventario"],
  sourceAmount: ["Use the recorded request", "Usar el monto reclamado registrado"],
  sourceHelp: [
    "Use the latest open reports. Charges, delays and reports already marked submitted or resolved stay separate.",
    "Usa los informes abiertos más recientes. Los cargos, retrasos y casos ya presentados o resueltos quedan aparte.",
  ],
  sourceCheck: [
    "Review names and counts. The list can miss a link between a box and its contents. Request payment for the same loss only once.",
    "Revisa nombres y cantidades. La lista puede no detectar que un artículo estaba en una caja. Reclama cada pérdida una sola vez.",
  ],
  uncertain: [
    "Check the count or box label in the delivery record before using this report.",
    "Verifica la cantidad o la etiqueta de la caja en el registro de entrega antes de usar este informe.",
  ],
  lockedCount: [
    "Affected counts come from the delivery check. Correct them there before using this report.",
    "Las cantidades provienen de la revisión de la entrega. Corrígelas allí antes de usar el informe.",
  ],
  piece: ["Property description", "Descripción del bien"],
  item: ["Item", "Artículo"],
  box: ["Box", "Caja"],
  missing: ["Missing", "Faltan"],
  damaged: ["Received damaged", "Recibidos con daños"],
  detail: ["Damage or loss details", "Detalles del daño o la pérdida"],
  detailHelp: [
    "For damage, describe what you found. For missing pieces, details are optional.",
    "Si hay daños, describe lo que observaste. Para artículos faltantes, los detalles son opcionales.",
  ],
  money: ["Requested for this line (USD)", "Monto reclamado por este renglón (USD)"],
  math: [
    "Enter one amount for the whole line. Include only affected pieces. A damaged piece you received cannot also be missing. Don’t add repair and replacement for the same damage.",
    "Escribe un monto por todo el renglón. Incluye solo las piezas afectadas. Una pieza recibida con daños no puede también faltar. No sumes reparación y reemplazo por el mismo daño.",
  ],
  total: ["Total requested", "Total reclamado"],
  preview: ["Review the letter", "Revisar la carta"],
  previewHelp: [
    "Check the carrier, amount and assertion of responsibility. Your own descriptions stay in the language you wrote them.",
    "Verifica el transportista, el monto y la declaración de responsabilidad. Tus descripciones se mantienen en el idioma original.",
  ],
  intent: [
    "I checked the shipment and carrier independently. I want to hold this carrier responsible and request the amount shown. I checked for duplicate losses.",
    "Verifiqué el envío y el transportista por mi cuenta. Quiero responsabilizar a este transportista y reclamar el monto indicado. Revisé que no haya pérdidas duplicadas.",
  ],
  privateCopy: [
    "I checked this copy for private details and chose what to include.",
    "Revisé los datos privados de esta copia y elegí qué incluir.",
  ],
  next: ["Before sending it yourself", "Antes de enviarla por tu cuenta"],
  send: [
    "Check the carrier’s process and deadline now. Add the required documents, contact information and signature separately. Keep a dated copy of everything and proof the carrier received it.",
    "Confirma ahora el proceso y el plazo del transportista. Adjunta los documentos necesarios, los datos de contacto y la firma por separado. Conserva copias fechadas y prueba de recepción por el transportista.",
  ],
  later: ["After the carrier receives it", "Tras la recepción por el transportista"],
  laterHelp: [
    "Save the receipt date, carrier’s claim number and correspondence. Pick a reminder date. A reminder doesn’t set or extend a deadline.",
    "Guarda la fecha de recepción, el número de reclamo y la correspondencia. Elige un recordatorio. Un recordatorio no fija ni amplía ningún plazo.",
  ],
  actual: [
    "Only the letter is included here. Supporting evidence must be supplied separately.",
    "Aquí solo se incluye la carta. Envía los comprobantes por separado.",
  ],
  practice: ["Practice only · fictional move", "Solo práctica · mudanza ficticia"],
  letter: ["Written claim for loss or damage", "Reclamo por escrito por pérdida o daño"],
  claimTo: ["To", "Para"],
  claimFrom: ["From", "De"],
  claimRef: ["Shipment reference", "Referencia del envío"],
  assertion: [
    "I hold the carrier identified above responsible for the following loss or damage to my shipment. I request payment of",
    "Responsabilizo al transportista indicado por la siguiente pérdida o daño de mis bienes. Solicito el pago de",
  ],
  rowAmount: ["Amount requested for this line", "Monto reclamado por este renglón"],
  receipt: [
    "Please acknowledge this claim in writing with the date received and your claim number. Please tell me how to arrange an inspection and provide supporting documents, and send your decision in writing.",
    "Por favor, confirmen este reclamo por escrito con la fecha de recepción y el número de reclamo. Indiquen cómo coordinar una inspección y aportar comprobantes, y comuníquenme su decisión por escrito.",
  ],
  required: ["Complete this field.", "Completa este campo."],
  badText: [
    "Use one short line. Remove private information, links, codes and instructions to pay.",
    "Usa un renglón breve. Quita los datos privados, enlaces, códigos e instrucciones de pago.",
  ],
  badReference: [
    "Check the shipment ID. Use up to 48 letters, numbers, spaces, hyphens or slashes. If it resembles a phone or card number, complete the carrier’s form separately.",
    "Revisa la referencia de envío. Usa hasta 48 letras, números, espacios, guiones o barras. Si parece un teléfono o número de tarjeta, completa por separado el formulario del transportista.",
  ],
  badDate: ["Choose a real calendar date for the letter.", "Elige una fecha válida para la carta."],
  badCount: [
    "Enter 0 to 500 for each count, up to 500 affected pieces per line. Use at least one affected piece.",
    "Escribe de 0 a 500 en cada cantidad, hasta 500 piezas afectadas por renglón. Indica al menos una pieza afectada.",
  ],
  badAmount: [
    "Enter a positive USD amount up to $9,999,999.99. Use a period and up to two decimal places.",
    "Indica un monto positivo en dólares hasta $9,999,999.99. Usa punto y hasta dos decimales.",
  ],
  badLine: [
    "Identify the property in a short description. Include damage details if a piece arrived damaged.",
    "Identifica el bien con una descripción breve. Añade detalles si una pieza llegó dañada.",
  ],
  badService: [
    "Choose the type of trip. If you are unsure, select the option for other routes.",
    "Elige el tipo de traslado. Si tienes dudas, elige la opción de otra ruta.",
  ],
  empty: [
    "Choose at least one loss or add it by hand.",
    "Elige al menos una pérdida o agrégala a mano.",
  ],
  limit: [
    "This letter supports up to 100 lines. Ask the carrier how to provide a longer list.",
    "Esta carta admite hasta 100 renglones. Pregunta al transportista cómo presentar una lista más larga.",
  ],
  duplicate: [
    "Two property descriptions match. Add a distinguishing detail or remove the duplicate.",
    "Dos descripciones coinciden. Añade un detalle para distinguirlas o quita el duplicado.",
  ],
  overlap: [
    "The box and a listed item may cover the same loss. Keep only one request for the affected property.",
    "La caja y un artículo de la lista pueden referirse a la misma pérdida. Conserva un solo reclamo para el bien afectado.",
  ],
  separate: [
    "These reports refer to different offers. Check each shipment and prepare a separate letter if needed.",
    "Los informes se refieren a distintas ofertas. Revisa cada envío y prepara una carta por separado si corresponde.",
  ],
  stale: [
    "The source or review changed. Start a new letter from the current reports.",
    "Cambió el registro o la revisión. Comienza una carta nueva con los informes actuales.",
  ],
  reviewFirst: [
    "Review this version and confirm each statement before making a copy.",
    "Revisa esta versión y confirma cada declaración antes de hacer una copia.",
  ],
  discard: ["Discard this working letter?", "¿Descartar este borrador?"],
  forget: [
    "Closing clears your edits and selections here. Keep a copy first if you want one. Existing move records won’t change.",
    "Al cerrar se borran tus cambios y selecciones de aquí. Guarda antes una copia si la necesitas. No se modificarán los registros de la mudanza.",
  ],
  cancel: ["Keep editing", "Seguir editando"],
  leave: ["Discard letter", "Descartar carta"],
  close: ["Close", "Cerrar"],
  edit: ["Edit letter", "Editar carta"],
  back: ["Back", "Atrás"],
  proceed: ["Continue", "Continuar"],
  copy: ["Copy letter", "Copiar carta"],
  print: ["Print or save as PDF", "Imprimir o guardar como PDF"],
  copied: [
    "Copied to the clipboard. No claim sent.",
    "Carta copiada al portapapeles. No se envió ningún reclamo.",
  ],
  copyFailed: [
    "Couldn’t verify the copy. Select the reviewed text manually or use Print.",
    "No se pudo verificar la copia. Selecciona el texto revisado a mano o usa Imprimir.",
  ],
  writing: ["Preparing a copy…", "Preparando una copia…"],
  reset: ["Start a new letter", "Comenzar otra carta"],
  language: ["Español", "English"],
};
export const rules = {
  washington: {
    before: ["waTime", "waProof"],
    after: ["waAfter"],
    links: ["waRule", "waGuide", "waReply"],
  },
  interstate: {
    before: ["fedTime", "fedProof"],
    after: ["fedAfter"],
    links: ["fedGuide", "fedRule", "fedInvestigation", "fedAck", "fedReply"],
  },
  other: { before: ["otherTime"], after: [], links: [] },
  selfMove: { before: ["selfTime"], after: [], links: [] },
};
export const language = (lang) => (key) => words[key][lang === "es" ? 1 : 0];

// One-line untrusted fields. References have their own restricted alphabet.
// Check both literal and compatibility-normalized text on each platform.
export const patterns = {
  unreadable: String.raw`[\p{Cc}\p{Cf}\p{Zp}\p{Zl}\p{Cs}\p{Co}\p{Sc}\u034f\u115f\u1160\u17b4\u17b5\u180b-\u180f\u3164\ufe00-\ufe0f\uffa0\ufffc\ufffd]|[\\<>{}@]`,
  hasText: String.raw`\p{L}`,
  idText: `^[A-Za-z0-9][A-Za-z0-9 /_-]{0,47}$`,
  riskyID: `(?:[0-9][ /_-]*){13}|(?<![0-9])[0-9]{3}[ /_-]+[0-9]{3}[ /_-]+[0-9]{4}(?![0-9])`,
  avoid: String.raw`(?<![\p{L}\p{M}])(?:deposit|zelle|venmo|cash ?app|pay ?pal|wire (?:money|funds|transfer)|pay|payment|send (?:money|funds|cash|usd)|account|routing|bank|credit|debit|gift cards?|bitcoin|crypto|password|access|passcode|combinati[oó]n|gate code|door code|lock box|alarm|dial|key safe|(?:locker|llaves?|casillero|taquilla|port[oó]n|wifi|teclado)(?=[ .:/#]*\p{Nd})|enter (?:at|via)|fax|call me|https?|www|tel|sms|mailto|ftp|banking|bizum|pago|pagar|pague|paga|transferencia|efectivo|banco|cuenta|tarjeta|contrase[nñ]a|combinaci[oó]n|alarma|acceso|interfono|celular|ubicaci[oó]n|portal)(?![\p{L}\p{M}])`,
  tooManyDigits: String.raw`(?:\p{Nd}[\p{Pd}().#*/\p{Zs}]{0,6}){7}`,
};
export const sizes = { to: 100, from: 100, reference: 48, piece: 100, detail: 240 };
export const limit = 100;
export const steps = ["guide", "shipment", "property", "preview"];
export const routeKeys = Object.keys(rules);
