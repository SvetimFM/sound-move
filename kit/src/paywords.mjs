// Fixed language for the temporary payment check. No incoming message,
// business name, payment record or personal detail is a phrase or URL.
import * as Aid from "./assistance.mjs";
import * as G from "./cautions.mjs";

export const words = {
  entry: ["Payment request or money already sent?", "¿Le piden dinero o ya pagó?"],
  pressureEntry: ["Check the payment request", "Revisar la solicitud de pago"],
  sentEntry: ["Get help by payment method", "Ver qué hacer según el pago"],
  before: ["Before you pay", "Antes de pagar"],
  after: ["Act quickly", "Actúe cuanto antes"],
  helpTitle: ["Payment help", "Ayuda con un pago"],
  language: ["Español", "English"],
  first: [
    G.LINES.first,
    "Detenga la transferencia. Busque el teléfono de la empresa en el registro oficial o por otra vía independiente. No use los enlaces, códigos QR ni teléfonos del mensaje.",
  ],
  codeWarning: [
    "Never share a sign-in or verification code.",
    "Nunca comparta un código de acceso o verificación.",
  ],
  sent: [
    G.LINES.sent,
    "Contacte ya al proveedor del pago. Abra la aplicación que usa habitualmente o llame al número de su tarjeta. Explique qué pasó. Pregunte cómo detener, disputar o revertir el pago.",
  ],
  truth: [
    "Say whether you made the payment after being misled, didn’t make it, or aren’t sure. If you shared a code, contact the account provider now even if no money moved.",
    "Explique si pagó porque le engañaron, si no hizo el pago o si tiene dudas. Si compartió un código, avise ya al proveedor de la cuenta aunque no haya salido dinero.",
  ],
  preserve: [
    G.LINES.preserve,
    "Guarde el recibo, los mensajes, el nombre de quien cobró, la hora y el número de caso. Quizás no recupere el dinero. No pague a quien prometa recuperarlo por un cargo.",
  ],
  switchSent: Aid.words.sent,
  switchRequest: ["Check a new request", "Revisar otra solicitud"],
  show: Aid.words.show,
  office: Aid.words.askOffice,
  provider: Aid.words.askProvider,
  verify: [
    G.LINES.verify,
    "«¿Su oficina pidió este pago? Confírmeme por escrito el equipo, quién cobra, cómo se paga, el precio total, los pagos ya descontados y el recibo que me darán».",
  ],
  request: Aid.words.sentRequest,
  context: ["From this move", "Datos y avisos de esta mudanza en inglés"],
  gone: [
    "The offer is no longer available. Recheck the original paperwork.",
    "La oferta ya no está disponible. Revise los documentos originales.",
  ],
  record: [
    "Opening the record clears the temporary answers below.",
    "Al abrir el registro se borran las respuestas temporales.",
  ],
  registry: ["Find the office independently", "Buscar la oficina en el registro en inglés"],
  contacts: ["Mover help", "Ayuda con la mudanza"],
  here: ["What happened?", "¿Qué pasó?"],
  choose: [
    "Select anything that applies to see steps you can take.",
    "Marque lo que le ocurrió para ver qué puede hacer.",
  ],
  reviewWords: ["Check words in a message", "Revisar palabras de un mensaje"],
  excerpt: ["Short excerpt", "Frase breve"],
  read: [
    G.LINES.read,
    "Use una frase breve. Quite nombres, enlaces, números de cuenta, códigos y direcciones. Homer borra la frase al revisarla. No se guarda con su mudanza.",
  ],
  clears: [
    "Switching language or task, opening help or leaving this screen clears the text.",
    "Cambiar de idioma o de tarea, abrir la ayuda o salir de esta pantalla borra el texto.",
  ],
  check: ["Check words and clear text", "Revisar y borrar el texto"],
  marked: ["Word match · check context", "Coincidencia · revise el contexto"],
  limits: [
    G.LINES.limits,
    "Solo se buscaron palabras. Un ejemplo o un aviso de «no pague» también pueden coincidir. Marque solo lo que ocurrió. Otras frases podrían pasar inadvertidas.",
  ],
  none: [
    G.LINES.none,
    "No hay coincidencias. El mensaje aún podría ser peligroso. Verifique por su cuenta quién cobra y la forma de pago.",
  ],
  tooLong: [
    G.LINES.tooLong,
    "El texto es demasiado largo. Use una frase breve o revise la lista por su cuenta.",
  ],
  what: ["What did you send?", "¿Qué envió o compartió?"],
  also: ["If they got more than a payment", "Si consiguieron algo más que un pago"],
  identity: ["My identity information", "Mis datos de identidad"],
  identityStep: [
    "If you gave out a Social Security number, check the FTC steps for exposed information. If someone has used your identity, start a report and a recovery plan at IdentityTheft.gov.",
    "Si dio su número de Seguro Social, revise los pasos de la FTC para proteger sus datos. Si alguien usó su identidad, inicie un reporte y un plan de recuperación en RobodeIdentidad.gov.",
  ],
  device: ["Access to my phone or computer", "Acceso a mi teléfono o computadora"],
  deviceStep: [
    "Stop the session. Get help from a provider you find yourself. Check the device with current security software. Use a trusted device to secure your accounts and turn on two-factor authentication.",
    "Cierre la sesión. Busque por su cuenta un proveedor de confianza. Revise el dispositivo con software de seguridad actualizado. Desde un equipo de confianza, proteja sus cuentas y active la verificación en dos pasos.",
  ],
  follow: ["Now someone wants a fee to help", "Ahora alguien cobra por ayudarme"],
  followStep: [
    "End the exchange. Don’t give money, bank details or personal information to an unexpected caller promising a refund. Follow up directly with the original provider using its official channel.",
    "Termine el contacto. Si alguien le ofrece un reembolso sin que usted se lo haya pedido, no le dé dinero ni datos personales o bancarios. Consulte directamente al proveedor original por su canal oficial.",
  ],
  privacy: [
    G.LINES.privacy,
    "Esta revisión es temporal. No llama, paga, envía reportes ni cambia sus registros.",
  ],
  online: ["Official links need internet.", "Los enlaces oficiales requieren internet."],
  avoid: ["FTC · avoiding scams", "FTC · cómo evitar una estafa"],
  flags: ["FMCSA · mover warning signs", "FMCSA · señales de alerta en mudanzas (en inglés)"],
  blanks: ["FMCSA · blank documents", "FMCSA · documentos en blanco (en inglés)"],
  recover: ["FTC · getting help by payment type", "FTC · qué hacer según la forma de pago"],
  code: ["FTC · verification codes", "FTC · códigos de verificación"],
  refund: ["FTC · recovery scams", "FTC · estafas de reembolso"],
  report: ["FTC · report a suspected scam", "FTC · reportar una posible estafa"],
  exposedId: ["FTC · my information was exposed", "FTC · expusieron mis datos"],
  stolenId: ["FTC · someone used my identity", "FTC · alguien usó mi identidad"],
  returnHelp: ["Back to mover help", "Volver a la ayuda con la mudanza"],
  held: Aid.words.held,
  finish: ["Done", "Listo"],
  print: ["Print public steps", "Imprimir pasos sin datos personales"],
  privatePrint: [
    "Blank payment guide. No selections or household details.",
    "Guía de pagos sin respuestas ni datos del hogar.",
  ],
};

export const extra = ["identity", "device", "follow"];
export const beforeLinks = ["avoid", "flags", "blanks"];
export const afterLinks = ["recover", "code", "exposedId", "stolenId", "refund", "report"];

export function language(lang) {
  return (key) => words[key][lang === "es" ? 1 : 0];
}
export function reference(key, lang) {
  if (![...beforeLinks, ...afterLinks].includes(key)) return null;
  return lang === "es" && Object.hasOwn(G.LINKS, `${key}ES`) ? `${key}ES` : key;
}
