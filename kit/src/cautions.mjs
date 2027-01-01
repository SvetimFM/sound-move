// Authored public copy. These keys, labels and prompts are also compiled into
// HomerDomain by kit/make-cautions.mjs. Never use message content in a link.
import * as Aid from "./assistance.mjs";
export const LINKS = {
  avoid: "https://consumer.ftc.gov/articles/how-avoid-scam",
  recover: Aid.sites.recover,
  recoverES: Aid.sites.recoverES,
  avoidES: "https://consumidor.ftc.gov/articulos/como-evitar-una-estafa",
  reportES: "https://reportefraude.ftc.gov/",
  refundES: "https://consumidor.ftc.gov/articulos/estafas-de-reembolso-y-recuperacion",
  codeES:
    "https://consumidor.ftc.gov/alertas-para-consumidores/2024/03/que-es-un-codigo-de-verificacion-y-por-que-me-lo-pediria-alguien",
  exposedId: "https://www.identitytheft.gov/databreach",
  exposedIdES: "https://www.robodeidentidad.gov/databreach",
  stolenId: "https://www.identitytheft.gov/",
  stolenIdES: "https://www.robodeidentidad.gov/",
  report: "https://reportfraud.ftc.gov/",
  refund:
    "https://consumer.ftc.gov/consumer-alerts/2026/08/have-you-lost-money-scam-watch-scammers-who-say-they-can-help",
  code: "https://consumer.ftc.gov/consumer-alerts/2024/03/whats-verification-code-why-would-someone-ask-me-it",
  flags: "https://www.fmcsa.dot.gov/protect-your-move/red-flags",
  blanks: "https://www.fmcsa.dot.gov/protect-your-move/blank-document-warning",
  federalEstimate: "https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartD",
  localEstimate: "https://www.utc.wa.gov/MovingGuide",
};
export const LINES = {
  receipt:
    "Use one bill in USD. Enter the full total before payments, the credits shown and what they want paid now. Leave unknowns blank. Enter 0 only if confirmed.",
  receiptLimit:
    "Leave out separate extra requests. An expected deposit isn’t a payment. These temporary figures won’t change your ledger.",
  release:
    "For some nonbinding estimates, the regulator discusses 110% of the written estimate when explaining release of goods at delivery. This compares the whole bill before credits, with no extra charges added.",
  releaseLimit:
    "This example can’t tell you what to pay, what you owe in the end or whether a law was broken. Check the original paperwork with the regulator.",
  ask: "“Please separate the full charges from the payment required for release. Which estimate and tariff apply? How did you credit the payments, and what would you bill later?”",
  wa: "Wholly within Washington · UTC. Ask how any supplemental estimate, change in inventory or separate service affects release.",
  federal:
    "Between US states · FMCSA. Ask about added services and tariff charges for “impracticable operations,” such as unusual access work.",
  first:
    "Pause the transfer. Call the company using a number from the regulator or another independent source. Skip links, QR codes and callback numbers in the request.",
  verify:
    "“Did you issue this request? Please confirm the crew, who gets paid, how you accept payment, the full price, credits and receipt in writing.”",
  sent: "Contact the payment provider now. Open its usual app or use the number on your card. Explain what happened and ask whether the payment can be stopped, disputed or reversed.",
  preserve:
    "Keep the receipt, messages, payee, time and any case number. Recovery is uncertain. Don’t pay someone who promises to recover the money for a fee.",
  read: "Check a short excerpt here only. Remove names, links, account numbers, codes and addresses first. Homer clears the field after checking and leaves it out of your move.",
  limits:
    "These are word matches. Quoted advice and “don’t pay” warnings can match too. Check only what actually happened. Missed wording is possible.",
  none: "No matching phrases. A message can still be unsafe. Check the recipient and payment method independently.",
  tooLong: "This excerpt is too long to check. Use a short sentence or review the list yourself.",
  privacy:
    "This check is temporary. It won’t make a call or payment, update your ledger or send a report.",
};
export const TOPICS = [
  {
    key: "hold",
    nameES: "No quieren entregar mis cosas",
    actionES:
      "Si hay peligro, póngase a salvo. Pida por escrito la ubicación de sus cosas, el motivo y las condiciones para entregarlas. Pida hablar con un supervisor. Guarde la prueba de lo que ofreció pagar. Consulte a la agencia que cubre todo el traslado.",
    name: "They won’t release my things",
    action:
      "Prioritize safety. Get the location, reason for the hold, terms for release and supervisor’s name in writing. Save proof of any payment offered and call the regulator for the whole trip.",
    words: [
      "won t unload",
      "won t release",
      "will not unload",
      "will not release",
      "refuse to deliver",
      "hold your goods",
      "hold your things",
      "holding your belongings",
      "before we unload",
      "release fee",
      "no delivery until",
      "no entregaremos",
      "no descargamos",
      "no entregamos",
      "no vamos a entregar",
      "no lo entregamos",
      "no van a entregar",
      "no descargaremos",
      "no descargan",
      "no vamos a descargar",
      "antes de descargar",
      "retenemos sus cosas",
      "retenemos tus cosas",
      "hasta que pague",
      "hasta que pagues",
      "para liberar tus cosas",
    ],
  },
  {
    key: "code",
    nameES: "Me piden un código de acceso o verificación",
    actionES:
      "No comparta el código. Termine la conversación. Busque por su cuenta cómo contactar al proveedor de la cuenta. Si ya dio un código o una contraseña, siga ahora los pasos de recuperación.",
    name: "They want a login or verification code",
    action:
      "Keep the code private. End the exchange and contact the provider independently. If you shared a code or password, use the recovery steps now.",
    words: [
      "verification code",
      "login code",
      "one time code",
      "one time passcode",
      "one time password",
      "security code",
      "authenticator code",
      "read me the code",
      "send the code",
      "otp",
      "2fa",
      "codigo de verificacion",
      "codigo de acceso",
      "codigo de seguridad",
      "codigo de inicio de sesion",
      "codigo de un solo uso",
      "clave de un solo uso",
      "manda el codigo",
      "mandame el codigo",
      "envia el codigo",
      "enviame el codigo",
      "envienos el codigo",
      "digame el codigo",
      "dime el codigo",
      "leer el codigo",
      "lee el codigo",
      "lea el codigo",
      "comparte el codigo",
      "pasa el codigo",
      "pasame el codigo",
      "codigo que te llego",
      "codigo que le llego",
    ],
  },
  {
    key: "recipient",
    nameES: "Cambió la cuenta o la persona que cobra",
    actionES:
      "Compare el nombre de quien cobra con sus documentos. Busque el teléfono de la oficina por su cuenta. Pida que le confirmen a quién pagar y por qué cambió. El número que aparece al recibir la llamada puede ser falso.",
    name: "The payee or account changed",
    action:
      "Compare the payee with your paperwork. Call the independently listed office to confirm the recipient and explain the change. Don’t rely on the incoming caller ID.",
    words: [
      "new account",
      "new bank",
      "new recipient",
      "new payee",
      "changed banks",
      "changed our bank",
      "updated bank",
      "updated account",
      "different account",
      "personal account",
      "my account",
      "pay the driver",
      "new payment details",
      "nueva cuenta",
      "cuenta personal",
      "cuenta nueva",
      "otra cuenta",
      "cuenta diferente",
      "cambiamos de banco",
      "cambiamos de cuenta",
      "mi cuenta personal",
      "a mi cuenta",
      "nuevo beneficiario",
      "paga al chofer",
      "pagar al chofer",
      "pague al chofer",
      "pagale al conductor",
      "paga al conductor",
      "pague al conductor",
      "a nombre del conductor",
      "nuevos datos bancarios",
    ],
  },
  {
    key: "method",
    nameES: "Cambiaron las condiciones del pago",
    actionES:
      "Busque las formas de pago y las fechas en sus documentos originales. Pida a la oficina el motivo del cambio, la autorización por escrito y un recibo.",
    name: "They changed the payment terms",
    action:
      "Find the accepted methods and due dates in your original paperwork. Ask the office for the reason, written authority for the change and a receipt.",
    words: [
      "no longer take",
      "no longer accept",
      "new payment method",
      "no cards",
      "no checks",
      "cannot take cards",
      "card machine is down",
      "card reader is down",
      "no tarjetas",
      "no aceptamos tarjetas",
      "no aceptan tarjetas",
      "ya no aceptamos",
      "no aceptamos cheques",
      "sin tarjeta",
      "no se acepta tarjeta",
      "no funciona la terminal",
      "forma de pago cambio",
      "nuevo metodo de pago",
      "cambio la forma de pago",
    ],
  },
  {
    key: "gift",
    nameES: "Piden tarjetas de regalo",
    actionES:
      "No pague la mudanza con tarjetas de regalo ni comparta el número, el PIN o una foto. Si ya lo hizo, contacte de inmediato a la empresa que emitió la tarjeta.",
    name: "They asked for gift cards",
    action:
      "Don’t pay a mover by gift card or give anyone its number, PIN or photo. If you already shared it, contact the card issuer immediately.",
    words: [
      "gift card",
      "gift cards",
      "giftcard",
      "giftcards",
      "prepaid card",
      "tarjeta de regalo",
      "tarjetas de regalo",
      "tarjeta regalo",
      "tarjeta prepagada",
      "tarjetas prepagadas",
      "tarjeta de obsequio",
    ],
  },
  {
    key: "crypto",
    nameES: "Insisten en que pague con criptomonedas",
    actionES:
      "No envíe criptomonedas ni use un cajero de criptomonedas para pagar a quien se lo exige. Recuperar ese dinero puede ser muy difícil.",
    name: "They insist on cryptocurrency",
    action:
      "Don’t send coins or use a crypto ATM for a mover insisting on this method. These transfers can be hard to recover.",
    words: [
      "crypto",
      "cryptocurrency",
      "bitcoin",
      "btc",
      "ethereum",
      "usdt",
      "usdc",
      "cripto",
      "criptomonedas",
      "criptomoneda",
      "cajero de criptomonedas",
      "bitcoins",
    ],
  },
  {
    key: "transfer",
    nameES: "Exigen una transferencia o una aplicación de pago",
    actionES:
      "Si exigen una transferencia o una aplicación como única opción, no envíe el dinero. Verifique la empresa por su cuenta y revise qué formas de pago permite el acuerdo.",
    name: "They insist on a wire or payment app",
    action:
      "Don’t send money if they insist on a wire or payment app as the only option. Verify the company independently and ask what methods your agreement allows.",
    words: [
      "wire",
      "bank transfer",
      "moneygram",
      "western union",
      "zelle",
      "venmo",
      "cash app",
      "cashapp",
      "paypal",
      "friends and family",
      "transferencia bancaria",
      "haz una transferencia",
      "hacer una transferencia",
      "haga la transferencia",
      "por transferencia",
      "solo transferencia",
      "solo por transferencia",
      "manda una transferencia",
      "giro de dinero",
      "aplicacion de pago",
      "amigos y familiares",
    ],
  },
  {
    key: "cash",
    nameES: "Exigen efectivo",
    actionES:
      "Revise las formas de pago acordadas y quién puede cobrar. Confirme la cantidad con la oficina por su cuenta. Pida un recibo detallado con fecha.",
    name: "They demand cash",
    action:
      "Check the agreed methods and who is authorized to collect. Confirm the amount independently and ask for a dated, itemized receipt.",
    words: [
      "cash only",
      "only cash",
      "in cash",
      "need cash",
      "bring cash",
      "cash payment",
      "pay cash",
      "efectivo solamente",
      "solo efectivo",
      "en efectivo",
      "solamente efectivo",
      "solo se acepta efectivo",
      "puro efectivo",
      "traiga efectivo",
      "trae efectivo",
      "efectivo unicamente",
      "cash solamente",
    ],
  },
  {
    key: "deposit",
    nameES: "Quieren un anticipo grande",
    actionES:
      "Pregunte quién recibe el depósito, cómo se descuenta del total, cómo cancelar y cuánto le devolverían. Verifique antes el presupuesto escrito y quién hará la mudanza.",
    name: "They want a large advance",
    action:
      "Ask how the deposit will be credited, who holds it, how to cancel and what is refundable. Confirm the written quote and crew independently first.",
    words: [
      "deposit",
      "pay in full",
      "full payment",
      "upfront",
      "up front",
      "down payment",
      "deposito",
      "anticipo",
      "pago por adelantado",
      "por adelantado",
      "reserva con un pago",
      "paga la mitad",
      "pague la mitad",
      "deposito para reservar",
    ],
  },
  {
    key: "blanks",
    nameES: "Me piden firmar un documento en blanco",
    actionES:
      "No firme documentos en blanco. Pregunte qué falta y por qué. Lea el total revisado y el inventario. Guarde ambas versiones. Algunos datos, como el peso real, pueden conocerse después.",
    name: "They want a blank form signed",
    action:
      "Don’t sign blank paperwork. Ask what remains open and why. Read the revised total and inventory and keep both versions. Some shipment details can be determined later.",
    words: [
      "blank form",
      "blank document",
      "sign blank",
      "sign the blank",
      "leave it blank",
      "fill in later",
      "fill it in later",
      "sign now",
      "revised written estimate",
      "rescission of old estimate",
      "firma en blanco",
      "firme en blanco",
      "firmar en blanco",
      "firma aqui en blanco",
      "documento en blanco",
      "contrato en blanco",
      "hoja en blanco",
      "lo llenamos despues",
      "lo rellenamos luego",
    ],
  },
  {
    key: "hurry",
    nameES: "Me presionan para decidir ahora",
    actionES:
      "Si puede hacerlo sin riesgo, tome distancia y hable con alguien de confianza. Pida cantidades, plazos y cambios por escrito. Verifique por su cuenta aunque le den muy poco tiempo.",
    name: "They want an immediate decision",
    action:
      "Step away if safe and talk to someone you trust. Get amounts, deadlines and changes in writing. Don’t let a countdown replace an independent check.",
    words: [
      "right now",
      "pay now",
      "pay today",
      "immediately",
      "urgent",
      "last chance",
      "final warning",
      "today only",
      "within minutes",
      "don t tell",
      "do not tell",
      "pague ahora",
      "ahora mismo",
      "urgente",
      "paga ahora",
      "pagar ahora",
      "paga ya",
      "pague ya",
      "pago inmediato",
      "paga de inmediato",
      "pague de inmediato",
      "en cinco minutos",
      "ultimos minutos",
      "debe pagar hoy",
      "tienes que pagar hoy",
      "antes de que venza",
    ],
  },
];
export const RECOVERY = [
  {
    key: "bank",
    nameES: "Transferencia bancaria, Zelle o tarjeta de débito",
    actionES:
      "Avise ya a su banco o cooperativa de crédito. Explique si ordenó la transferencia y qué le dijeron. Pregunte si pueden revertir el pago y devolverle el dinero.",
    name: "Bank transfer, Zelle or debit card",
    action:
      "Contact the bank or credit union immediately and ask about reversal or a refund. Tell them whether you authorized the transfer.",
  },
  {
    key: "credit",
    nameES: "Tarjeta de crédito",
    actionES:
      "Llame al emisor al número que figura al dorso de la tarjeta. Explique cómo ocurrió el cargo. Pregunte cómo disputarlo y pedir un reembolso.",
    name: "Credit card",
    action:
      "Call the card issuer using the number on the card. Describe the charge accurately and ask how to dispute it.",
  },
  {
    key: "app",
    nameES: "Aplicación de pago",
    actionES:
      "Use la sección de ayuda oficial de la aplicación. Reporte la operación y pida que reviertan el pago. Avise también al banco o emisor de la tarjeta vinculada.",
    name: "Payment app",
    action:
      "Use the app’s official help channel to report the transaction and ask for a reversal. Contact the linked bank or card issuer too.",
  },
  {
    key: "wire",
    nameES: "Empresa de giros de dinero",
    actionES:
      "Comuníquese de inmediato con la empresa de giros por su canal oficial. Tenga el recibo a mano. Pregunte si pueden detener el giro o devolverle el dinero.",
    name: "Wire transfer company",
    action:
      "Contact the transfer service immediately. Provide the receipt reference through its official channel and ask if it can stop or reverse the transfer.",
  },
  {
    key: "gift",
    nameES: "Tarjeta de regalo",
    actionES:
      "Llame ahora al número del dorso. Pida que bloqueen el saldo restante y solicite un reembolso. Guarde la tarjeta y el recibo.",
    name: "Gift card",
    action:
      "Use the number on the card to reach the issuer now. Ask to block remaining funds and request a refund. Keep the card and receipt.",
  },
  {
    key: "crypto",
    nameES: "Criptomonedas",
    actionES:
      "Avise de inmediato a la plataforma de intercambio o al operador del cajero. Tenga la referencia de la operación a mano. Pregunte si es posible recuperar el dinero.",
    name: "Cryptocurrency",
    action:
      "Contact the exchange or crypto ATM operator immediately with the transaction reference. Ask if recovery is possible.",
  },
  {
    key: "cash",
    nameES: "Efectivo",
    actionES:
      "Si envió efectivo por correo, consulte enseguida al servicio de entrega si puede interceptarlo. Si lo entregó en persona, guarde el recibo y anote cuánto dio, cuándo, a quién y quién lo vio.",
    name: "Cash",
    action:
      "If mailed, contact the delivery service right away about interception. If handed over, keep any receipt and note the amount, time, recipient and witnesses.",
  },
  {
    key: "access",
    nameES: "Código o contraseña",
    actionES:
      "Avise ya al proveedor de la cuenta. Pídale ayuda para protegerla. Cambie la contraseña donde la haya usado, active la verificación en dos pasos y revise si hay actividad que no reconoce.",
    name: "A code or password",
    action:
      "Contact the account provider now. Ask for help securing the account. Change the password wherever you used it, enable two-factor authentication and check for unfamiliar activity.",
  },
];

// A bounded literal lookup. No account, browser request or model. Only keys
// from TOPICS leave the function, never raw text, links or telephone numbers.
export function topicsIn(text) {
  if (text.length > 4096 || new TextEncoder().encode(text).length > 4096) return null;
  const tokens = text
    .normalize("NFKD")
    .toLowerCase()
    .replace(/[\p{M}\p{Cf}]/gu, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
  const line = ` ${tokens} `;
  return TOPICS.filter((t) => t.words.some((w) => line.includes(` ${w} `))).map((t) => t.key);
}

// Why a delivery example is unavailable. Each reason includes a next question.
export const BILL_BLOCKS = [
  {
    key: "route",
    name: "Which rules cover this trip?",
    action:
      "Confirm the full route with the transport regulator. Only wholly Washington moves and moves between US states have examples here.",
  },
  {
    key: "service",
    name: "Check the service",
    action:
      "This example is for a hired household goods carrier. Ask your rental, storage, labor or container provider which payment terms apply.",
  },
  {
    key: "stage",
    name: "Confirm the timing",
    action:
      "Delivery and the final bill are different questions. Ask which payment terms apply now and when any remaining charges are billed.",
  },
  {
    key: "agreement",
    name: "Find the signed terms",
    action:
      "Confirm which written agreement controls. A quote, an extra charge and a proposed revision can’t establish the delivery amount.",
  },
  {
    key: "pricing",
    name: "Check the estimate type",
    action:
      "This example is limited to written nonbinding estimates. Ask how this price was set and where any change was authorized.",
  },
  {
    key: "company",
    name: "Check the actual carrier",
    action:
      "Confirm the carrier, registration, listed phone and payee with the independent office. Check the company again after a change or import.",
  },
  {
    key: "paper",
    name: "Check the written payment terms",
    action:
      "Resolve blank fields, cash requirements or unusual deposit terms with the office. Ask for a complete copy.",
  },
  {
    key: "revision",
    name: "Review all revisions",
    action:
      "Ask which version controls and when each change was accepted. Have the regulator review revised or supplemental paperwork.",
  },
  {
    key: "cargo",
    name: "Check the shipment",
    action:
      "Loss, damage or a partial delivery can change the calculation. Ask how the carrier accounted for the undelivered or affected pieces.",
  },
  {
    key: "scope",
    name: "Resolve differences in service",
    action:
      "Ask the carrier to reconcile the counts, weight, volume and all services. Check separate fees and any work outside the estimate with the regulator.",
  },
  {
    key: "stale",
    name: "Check the latest record",
    action:
      "The move changed or couldn’t be refreshed. Reopen this check after reviewing the current paperwork and payments.",
  },
];
export const BILL_QUESTIONS = [
  {
    key: "trip",
    name: "I confirmed the whole route shown here.",
    action:
      "One US household move with this carrier. I’m the individual shipper paying on delivery.",
  },
  {
    key: "paperwork",
    name: "This written nonbinding estimate controls.",
    action:
      "I checked its full price and contents against the signed copy from before loading. No revision, supplement or different payee.",
  },
  {
    key: "complete",
    name: "The entire shipment is here.",
    action: "One complete delivery. No loss, damage, split load or storage.",
  },
  {
    key: "services",
    name: "The same goods and services are covered.",
    action:
      "No changed quantities, requested extras, additional access work or special operations under the tariff.",
  },
  {
    key: "receipts",
    name: "I checked the invoice and all credits.",
    action:
      "The bill covers this shipment only. I checked receipts and refunds directly with the carrier.",
  },
];
