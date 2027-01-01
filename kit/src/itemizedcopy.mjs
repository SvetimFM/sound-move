const labels = {
  title: ["Check charges & credits", "Revisa cargos y descuentos"],
  review: ["Check the lines", "Revisa las partidas"],
  edit: ["Review a line", "Revisa una partida"],
  add: ["Add a line", "Añade una partida"],
  result: ["How the prices compare", "Compara las cifras"],
  close: ["Close and clear this check", "Cerrar y borrar esta revisión"],
  done: ["Done", "Cerrar"],
  back: ["Back", "Volver"],
  return: ["Back to the lines", "Volver a las partidas"],
  tryExample: ["Try an example", "Ver un ejemplo"],
  exit: ["Exit example", "Salir del ejemplo"],
  practice: [
    "Practice estimate. These numbers stay out of your quote.",
    "Presupuesto de ejemplo. Estas cifras no se pasarán a tu oferta.",
  ],
  cancel: ["Cancel", "Cancelar"],
  startOver: ["Start over", "Empezar de nuevo"],
  typed: ["Enter by hand", "Ingresar a mano"],
  formSource: ["Open quote form", "Formulario de la oferta"],
  current: ["Use current quote amounts", "Usar cifras de la oferta abierta"],
  using: [
    "You can start with the amounts in the open form. Check each against the document.",
    "Puedes empezar con las cifras del formulario abierto. Compáralas con el documento.",
  ],
  intro: [
    "Do the charges and credits add up to the written total? Keep deposits, rates and payments separate.",
    "¿La suma de cargos y descuentos coincide con el total escrito? Separa los depósitos, las tarifas y los pagos.",
  ],
  instructions: [
    "Paste one labeled price per line, including the dollar sign. Use a minus sign or parentheses for a credit. Enter a missing amount by hand.",
    "Pega un precio por línea con su descripción y el símbolo $. Usa el signo menos o paréntesis para los descuentos. Añade a mano las cifras que falten.",
  ],
  paste: ["Price lines from the estimate", "Partidas del presupuesto"],
  pasteOnly: [
    "Leave out names, addresses, access codes and payment information. Include any revised prices. Keep the original separately.",
    "Omite nombres, direcciones, códigos de acceso y datos de pago. Incluye los precios revisados. Guarda el original por separado.",
  ],
  limits: [
    "USD only. Up to 200 KB, 500 charges or credits, one total and one deposit.",
    "Solo dólares de EE. UU. Hasta 200 KB, 500 cargos o descuentos, un total y un depósito.",
  ],
  read: ["Read price lines", "Leer las partidas"],
  privateNote: [
    "This check stays in this tab. Closing it clears the worksheet. Only prices you choose can go to an open quote form.",
    "Esta revisión se queda en esta pestaña. La hoja se borra al cerrarla. Solo las cifras que elijas pueden pasar al formulario de la oferta.",
  ],
  example: [
    "Moving service: $5,000.00\nPacking credit: −$300.00\nFuel: $150.00\nParking: $95.00\nTotal: $4,850.00\nDeposit: $200.00",
    "Transporte: $5,000.00\nDescuento por embalaje: −$300.00\nCombustible: $150.00\nEstacionamiento: $95.00\nTotal: $4,850.00\nDepósito: $200.00",
  ],
  line: ["Line", "Línea"],
  manual: ["Entered by hand", "Ingreso manual"],
  from: ["Original", "Original"],
  proposal: [
    "Compare every line with the original, including signs and any changes on later pages. Add missing charges. Leave out subtotals, hourly rates and payments.",
    "Compara cada partida con el original, incluidos los signos y los cambios en otras páginas. Agrega los cargos que falten. Excluye subtotales, tarifas por hora y pagos.",
  ],
  other: ["Other lines without a recognized price", "Otras líneas sin precio reconocido"],
  checkOther: ["Check the original for anything missed.", "Revisa el original por si falta algo."],
  open: ["Needs review", "Pendiente"],
  charge: ["Charge", "Cargo"],
  credit: ["Credit or discount", "Crédito o descuento"],
  total: ["Written total", "Total escrito"],
  deposit: ["Deposit requested", "Depósito solicitado"],
  omit: ["Left out", "Excluida"],
  type: ["How should this line count?", "¿Cómo se usa esta partida?"],
  chooseRole: ["Choose a type", "Elige un tipo"],
  description: ["Short service name", "Nombre del servicio"],
  labelHint: [
    "Use a few words. Leave out personal details.",
    "Usa pocas palabras. Omite los datos personales.",
  ],
  price: ["Amount in USD", "Monto en USD"],
  priceHelp: [
    "Use a decimal point, as in 1200.50. For a credit, choose Credit and enter the amount once.",
    "Usa el punto decimal, como en 1200.50. Para un descuento, elige Crédito e ingresa el monto una sola vez.",
  ],
  leave: ["Leave out", "Excluir"],
  remove: ["Remove", "Quitar"],
  restore: ["Undo exclusion", "Volver a incluir"],
  change: ["Edit", "Editar"],
  record: ["Keep this line", "Guardar esta partida"],
  knownZero: [
    "Leave unknown figures out. Enter zero only when it is written.",
    "Omite las cifras desconocidas. Escribe cero solo si así figura en el documento.",
  ],
  ready: [
    "I checked all the charges, credits and exclusions against the full estimate.",
    "Comparé todos los cargos, descuentos y exclusiones con el presupuesto completo.",
  ],
  repeat: [
    "I checked that each repeated service should count separately.",
    "Verifiqué que cada servicio repetido se debe contar por separado.",
  ],
  duplicate: [
    "A service appears more than once. Leave out extra copies or confirm each is a separate line.",
    "Un servicio se repite. Excluye las copias o confirma que son partidas distintas.",
  ],
  multiple: [
    "Keep at most one written total and one deposit. Check versions with the mover before choosing.",
    "Conserva como máximo un total escrito y un depósito. Consulta las versiones con la empresa antes de elegir.",
  ],
  next: ["Next", "Siguiente"],
  previous: ["Previous", "Anterior"],
  of: ["of", "de"],
  only: ["Review flagged lines", "Ver las partidas por revisar"],
  all: ["All lines", "Todas las partidas"],
  flagged: ["To check", "Por revisar"],
  repeated: ["Repeated name", "Nombre repetido"],
  competing: ["Check which applies", "Verifica cuál corresponde"],
  changedRow: ["Edited", "Modificada"],
  noneYet: [
    "Start with the full price on the page or add the first charge. You can check a partial list.",
    "Empieza con el precio total escrito o agrega el primer cargo. Puedes revisar una lista parcial.",
  ],
  confirm: [
    "Check the lines against the full estimate, then mark the review box.",
    "Compara las partidas con el presupuesto completo y marca la casilla de revisión.",
  ],
  calculate: ["Compare amounts", "Comparar montos"],
  listed: ["Sum of selected lines", "Suma de las partidas elegidas"],
  fees: ["Charges", "Cargos"],
  credits: ["Credits subtracted", "Descuentos restados"],
  difference: ["Difference", "Diferencia"],
  missing: ["Not entered", "Sin ingresar"],
  higher: ["The written total is higher by", "El total escrito es mayor por"],
  lower: ["The written total is lower by", "El total escrito es menor por"],
  match: [
    "The selected lines match the written total.",
    "Las partidas elegidas suman el total escrito.",
  ],
  noSum: [
    "Add the itemized charges and credits to check the total.",
    "Añade el desglose de cargos y descuentos para verificar el total.",
  ],
  noTotal: [
    "Compare this sum with a full price in writing before you rely on it.",
    "Compara esta suma con el precio total por escrito antes de usarla.",
  ],
  negative: [
    "Credits exceed charges. Check the signs and any missing services.",
    "Los descuentos superan los cargos. Revisa los signos y los servicios que puedan faltar.",
  ],
  highDeposit: [
    "The deposit exceeds the written total. Ask for a written explanation before paying.",
    "El depósito supera el total escrito. Pide una explicación por escrito antes de pagar.",
  ],
  separateNote: [
    "A deposit request stays outside the sum. Check how it would be applied and refunded.",
    "El depósito solicitado se mantiene fuera de la suma. Verifica cómo se aplicaría y en qué casos se devolvería.",
  ],
  scope: [
    "This compares only the lines you included. It cannot establish the final bill, who is calling, or whether you should pay.",
    "Solo se comparan las partidas que incluiste. La suma no determina la factura final, quién te llama ni si debes pagar.",
  ],
  ask: ["Question for the mover", "Pregunta para la empresa"],
  askTip: [
    "Edit before using. Nothing is sent or saved.",
    "Revísala antes de usarla. No se envía ni se guarda.",
  ],
  select: ["Select question", "Seleccionar la pregunta"],
  transfer: ["Choose what to put in the form", "Elige qué cifras pasar al formulario"],
  transferTip: [
    "Only selected fields change. Check the quote again before saving. Returning clears this list and question.",
    "Solo se cambian los campos elegidos. Revisa la oferta antes de guardarla. Al volver se borran esta lista y la pregunta.",
  ],
  use: ["Update quote form", "Actualizar el formulario"],
  create: ["Start a quote", "Empezar una oferta"],
  before: ["Currently", "Valor actual"],
  checkValue: ["Check existing entry", "Revisa el valor actual"],
  now: ["Use", "Usar"],
  discard: ["Close and clear this worksheet?", "¿Cerrar y borrar esta hoja?"],
  reset: ["Discard these lines and start again?", "¿Borrar estas partidas y empezar de nuevo?"],
  discardEdit: ["Discard this edit?", "¿Descartar esta edición?"],
  discardQuestion: [
    "Back to the lines? This clears the edited question.",
    "¿Volver a las partidas? Se borrarán tus cambios en la pregunta.",
  ],
  discardPaste: ["Clear the paste and start by hand?", "¿Borrar el texto y empezar a mano?"],
  empty: [
    "Paste price lines or enter amounts by hand.",
    "Pega las partidas o ingresa las cifras a mano.",
  ],
  tooLong: [
    "Use up to 200 KB and 5,000 lines. Paste only prices from a single estimate.",
    "Usa hasta 200 KB y 5,000 líneas. Pega solo precios del mismo presupuesto.",
  ],
  longRow: [
    "One price line is too long. Use one labeled price per line, up to 300 characters.",
    "Una línea es demasiado larga. Escribe un precio con descripción por línea, hasta 300 caracteres.",
  ],
  currency: [
    "This check uses US dollars. Confirm the currency first and paste only USD prices. Nothing was converted.",
    "Esta hoja usa dólares de EE. UU. Confirma la moneda y pega solo precios en USD. No se convirtió ninguna cifra.",
  ],
  tooMany: [
    "This list is too large. Use up to 500 charges or credits, one total and one deposit. Check a longer list separately.",
    "La lista es demasiado larga. Usa hasta 500 cargos o descuentos, un total y un depósito. Revisa las listas más largas por separado.",
  ],
  private: [
    "Remove access instructions, codes or hidden characters before continuing.",
    "Quita las instrucciones de acceso, los códigos o los caracteres ocultos antes de continuar.",
  ],
  none: [
    "No price lines found. Include labels and dollar signs or enter the amounts by hand.",
    "No se encontraron precios. Incluye las descripciones y el símbolo $ o ingresa las cifras a mano.",
  ],
  direction: [
    "Choose a type and check the sign. Charges, totals and deposits need a positive amount or zero. Credits subtract a nonzero amount.",
    "Elige el tipo y revisa el signo. Los cargos, totales y depósitos requieren un monto positivo o cero. Los descuentos restan un monto distinto de cero.",
  ],
  amount: [
    "Use one USD amount up to $9,999,999.99 with up to two decimals, such as 1200.50.",
    "Usa un monto en USD de hasta $9,999,999.99 y dos decimales como máximo, por ejemplo 1200.50.",
  ],
  label: [
    "Use a service name up to 120 characters. Leave out private information, links and amounts.",
    "Escribe un servicio de hasta 120 caracteres. Omite datos personales, enlaces y montos.",
  ],
  separateLabel: [
    "This looks like a total, deposit, rate or payment. Choose its own type, enter the service name alone or leave it out.",
    "Parece un total, depósito, tarifa o pago. Elige el tipo de partida, escribe solo el nombre del servicio o exclúyelo.",
  ],
  leaveQuestion: [
    "Return to the quote and clear your edited question?",
    "¿Volver a la oferta y borrar tus cambios en la pregunta?",
  ],
  creditLabel: [
    "This looks like a discount. Choose Credit or correct the service name.",
    "Parece un descuento. Elige Crédito o corrige el nombre del servicio.",
  ],
  changed: [
    "This form changed. Close the check and compare the offer again.",
    "Cambió el formulario. Cierra esta revisión y vuelve a comparar la oferta.",
  ],
  choose: [
    "Select a written total or deposit first.",
    "Primero elige el total escrito o el depósito.",
  ],
  openLines: [
    "Edit or leave out each open line first. Use at most one total and one deposit.",
    "Primero edita o excluye las partidas pendientes. Usa como máximo un total y un depósito.",
  ],
  noPrices: ["Keep at least one amount to compare.", "Conserva al menos un monto para comparar."],
  unclear: [
    "Check the full line. Use a single confirmed USD amount or leave it out.",
    "Revisa la línea completa. Usa un solo monto confirmado en USD o excluye esta partida.",
  ],
  hidden: [
    "Check this line in the original. Private or unsupported text is hidden.",
    "Busca esta línea en el original. Se ocultó el texto privado o no compatible.",
  ],
  split: [
    "The label or amount is on another line. Check the original.",
    "La descripción o el monto aparece en otra línea. Mira el original.",
  ],
  mixed: [
    "This line could change both the deposit and the total. Check each in the original.",
    "Esta línea puede afectar tanto al depósito como al total. Revisa ambas cifras en el original.",
  ],
  version: [
    "Check whether this version still applies.",
    "Comprueba si esta versión sigue vigente.",
  ],
  sign: [
    "Check whether this amount should be added or subtracted.",
    "Verifica si este monto se debe sumar o restar.",
  ],
  unknown: ["Check which service this price covers.", "Verifica qué servicio cubre el monto."],
  rate: [
    "Looks like a rate or quantity. Keep it separate from a full charge.",
    "Parece una tarifa o cantidad. Sepárala del cargo completo.",
  ],
  separate: [
    "Looks like a subtotal, balance or payment. Check it separately.",
    "Parece un subtotal, saldo o pago. Revísalo por separado.",
  ],
};
export function words(lang) {
  return Object.fromEntries(
    Object.entries(labels).map(([key, pair]) => [key, pair[lang === "es" ? 1 : 0]]),
  );
}
