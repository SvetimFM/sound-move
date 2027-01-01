// Keep these labels off the move and outside the wrapper holding its contents.
// The only values supplied to the translator are fixed UI keys.
const labels = {
  retryCheck: [
    "Check interrupted. Choose the downloaded file again.",
    "Se interrumpió la comprobación. Vuelve a elegir el archivo descargado.",
  ],
  unsaved: [" · unsaved changes", " · cambios sin guardar"],
  footerActive: [
    "Kept in this tab. Save a copy before closing.",
    "Solo en esta pestaña. Guarda una copia antes de cerrar.",
  ],
  footer: [
    "Private to this tab. No sign-in or tracking.",
    "Solo en esta pestaña. Sin cuenta ni rastreo.",
  ],
  language: ["Español", "English"],
  cancel: ["Cancel", "Cancelar"],
  close: ["Close", "Cerrar"],
  done: ["Done", "Listo"],
  files: ["Files", "Archivos"],
  yourFiles: ["Your files", "Tus archivos"],
  save: ["Save copy", "Guardar copia"],
  open: ["Open a copy", "Abrir una copia"],
  privacy: ["Privacy & help", "Privacidad y ayuda"],
  working: [
    "You have changes in this tab. Save a copy before you leave.",
    "Hay cambios en esta pestaña. Guarda una copia antes de salir.",
  ],
  reopened: [
    "You opened an existing file. Save a new copy after any changes.",
    "Abriste un archivo existente. Guarda una copia nueva si haces cambios.",
  ],
  matched: [
    "You checked this version against a download. Save again after any changes.",
    "Esta versión coincide con la descarga que revisaste. Vuelve a guardar tras hacer cambios.",
  ],
  inTab: [
    "Homer keeps this plan only in the open tab. Closing or reloading can lose changes.",
    "Homer solo conserva el plan en la pestaña abierta. Si la cierras o la vuelves a cargar, puedes perder los cambios.",
  ],
  setup: [
    "Setup is still in this tab. Choose Make my plan to start a move you can save.",
    "Los datos iniciales solo están en esta pestaña. Pulsa «Make my plan» para crear una mudanza que puedas guardar.",
  ],
  none: [
    "There’s no move to save yet. You can open an existing copy below.",
    "Todavía no hay una mudanza que guardar. Puedes abrir una copia que ya tengas.",
  ],
  nextTime: [
    "To continue later, open this HTML guide and choose Open a copy. Pick the .json file you saved.",
    "Para continuar, abre esta guía HTML. Elige «Open a copy» o «Abrir una copia» y selecciona el archivo .json que guardaste.",
  ],
  stay: [
    "Keep this tab open until the file is checked.",
    "Mantén abierta esta pestaña hasta comprobar el archivo.",
  ],
  pending: [
    "Download not checked yet. Keep this tab open.",
    "Aún falta comprobar la descarga. Mantén abierta esta pestaña.",
  ],
  missing: ["A download still needs checking.", "Falta comprobar una descarga."],
  check: ["Check last download", "Comprobar la última descarga"],
  creating: ["Keep a private copy", "Guardar una copia privada"],
  prepare: ["Prepare protected copy", "Preparar copia protegida"],
  newPassword: ["New password", "Contraseña nueva"],
  again: ["Repeat password", "Repite la contraseña"],
  passwordRules: [
    "Use a unique password with 15 to 256 characters. Several unrelated words work well. Spaces and capitalization count.",
    "Usa una contraseña única de 15 a 256 caracteres. Puedes combinar varias palabras sin relación entre sí. Los espacios y las mayúsculas cuentan.",
  ],
  recovery: ["There’s no password recovery.", "No se puede recuperar la contraseña."],
  trusted: [
    "Use a trusted device. Homer doesn’t store your password. Your browser or password manager may offer to save it.",
    "Usa un dispositivo de confianza. Homer no guarda tu contraseña. El navegador o el gestor de contraseñas puede ofrecerte guardarla.",
  ],
  contents: [
    "This file includes the whole move, including dates, companies, inventory, notes, payments and issues.",
    "El archivo contiene toda la mudanza, incluidas las fechas, las empresas, el inventario, las notas, los pagos y los problemas.",
  ],
  choices: [
    "Your preferences and any spending limit are included.",
    "También incluye tus preferencias y el límite de gastos que hayas indicado.",
  ],
  rentalDetails: [
    "Includes private rental notes, descriptions and answers about deposits and keys. No photos are attached. Earlier downloads keep their own copies.",
    "Incluye notas privadas del alquiler, descripciones y respuestas sobre depósitos y llaves. No se adjuntan fotos. Las descargas anteriores conservan sus propios datos.",
  ],
  crew: [
    "Includes crew times, earlier readings and bill figures. Erasing a log here won’t remove it from copies already saved.",
    "Incluye los horarios de la cuadrilla, lecturas previas e importes de facturas. Borrar un registro aquí no lo borra de las copias guardadas.",
  ],
  reports: [
    "This includes delivery reports, amounts, notes, contacts and outcomes.",
    "Incluye informes de entrega, importes, notas, contactos y resultados.",
  ],
  dispute: [
    "A discrepancy you closed here needs another independent review when you reopen the file.",
    "Al abrir la copia tendrás que volver a comprobar por tu cuenta una discrepancia que marcaste como resuelta.",
  ],
  demo: [
    "This stays a fictional example. Exit the example to start your own move.",
    "Sigue siendo un ejemplo ficticio. Sal del ejemplo para empezar tu propia mudanza.",
  ],
  plain: ["Save without a password", "Guardar sin contraseña"],
  plainQuestion: ["Save without a password?", "¿Guardar sin contraseña?"],
  plainDownload: ["Download plain JSON", "Descargar JSON sin contraseña"],
  plainWarning: [
    "Anyone with this file can read and change it. Keep the download private.",
    "Cualquier persona que tenga el archivo podrá leer y cambiar los datos. Mantén la descarga en privado.",
  ],
  back: ["Go back to password protection", "Volver a la protección con contraseña"],
  prepared: ["Your protected copy is ready", "Tu copia protegida está lista"],
  notSaved: ["Nothing has been downloaded yet.", "Todavía no se ha descargado nada."],
  download: ["Download protected copy", "Descargar copia protegida"],
  keep: [
    "Keep the password somewhere safe and separate.",
    "Guarda la contraseña por separado en un lugar seguro.",
  ],
  lost: [
    "If you lose it, Homer can’t recover the file.",
    "Si la pierdes, Homer no puede recuperar el archivo.",
  ],
  compatible: [
    "Use this version of the guide or a compatible Homer app.",
    "Usa esta versión de la guía o una app de Homer compatible.",
  ],
  only: [
    "Only this download is protected. Your current tab, older files, printouts and calendar entries stay as they are.",
    "La contraseña solo protege esta descarga. La pestaña actual, los archivos anteriores, las hojas impresas y el calendario siguen igual.",
  ],
  phoneTitle: ["List from a phone", "Lista de un teléfono"],
  phoneHelp: [
    "On iPhone, choose Belongings → Take a list to a computer. Here, choose Open a copy and select the protected list. Check for duplicates before adding it. Keep the original move.",
    "En el iPhone, elige Belongings → Take a list to a computer. Aquí, pulsa Abrir una copia y elige la lista protegida. Revisa las líneas repetidas antes de añadirlas. Conserva la mudanza original.",
  ],
  phoneScope: [
    "This file contains selected belongings for planning. It can add lines to your list. It can’t replace a move or show what arrived.",
    "Este archivo contiene una selección de pertenencias para planificar. Puede añadir líneas a tu lista. No puede reemplazar una mudanza ni indicar qué llegó.",
  ],
  phonePrivate: [
    "You’ll see the names on this screen during review. Keep your screen private. Nothing has been added.",
    "Al revisar verás los nombres en esta pantalla. Mantén la pantalla en privado. Todavía no se añadió nada.",
  ],
  phoneExample: [
    "Exit the example before bringing in a personal list. Then choose Open a copy again.",
    "Sal del ejemplo antes de importar tu lista personal. Después vuelve a pulsar Abrir una copia.",
  ],
  phoneClosed: [
    "This move is closed. Keep a checked copy. Start another plan or reopen a move in progress, then choose the list again.",
    "Esta mudanza está cerrada. Conserva una copia comprobada. Inicia otro plan o abre una mudanza en curso. Después vuelve a elegir la lista.",
  ],
  phoneFull: [
    "This plan has reached 1,000 lines. Keep a checked copy and use another plan for this list.",
    "El plan ya tiene 1,000 líneas. Conserva una copia comprobada y usa otro plan para esta lista.",
  ],
  phoneActive: [
    "Review these lines against the belongings already in this plan. You can edit or skip each line.",
    "Compara las líneas con las pertenencias del plan actual. Puedes corregir u omitir cada línea.",
  ],
  phoneFresh: [
    "Check your starting details and review the list. Your plan starts when you confirm the lines to add.",
    "Comprueba los datos iniciales y revisa la lista. El plan empieza cuando confirmes las líneas que se van a añadir.",
  ],
  phoneLabels: [
    "The guide assigns new labels. “Phone carton” refers to the old box number. Check substitute names and keep the original labels nearby.",
    "La guía asigna etiquetas nuevas. «Phone carton» se refiere al número anterior de la caja. Revisa los nombres genéricos y ten a mano las etiquetas originales.",
  ],
  phoneLines: ["Lines to review", "Líneas para revisar"],
  phoneItems: ["Loose pieces", "Piezas sueltas"],
  phoneBoxes: ["Cartons", "Cajas"],
  phoneAside: ["Staying behind", "Se quedan"],
  phoneContinue: ["Review lines", "Revisar líneas en inglés"],
  phoneReview: [
    "Check similar names, counts and plans. “Add to belongings” adds the lines you keep as new entries. Save and check a new copy afterward.",
    "Revisa los nombres parecidos, las cantidades y los planes. «Add to belongings» añade las líneas elegidas como entradas nuevas. Después guarda y comprueba una copia nueva.",
  ],
  unlock: ["Unlock a saved copy", "Desbloquear una copia guardada"],
  password: ["File password", "Contraseña del archivo"],
  review: ["Unlock and review", "Desbloquear y revisar"],
  passwordHelp: [
    "Use the password for this file. Check spaces and capitalization. Homer can’t reset the password.",
    "Usa la contraseña de este archivo. Revisa los espacios y las mayúsculas. Homer no puede cambiar la contraseña.",
  ],
  visible: [
    "The contents will be visible in this tab. Review them before opening. Your current work stays in place until you choose to replace it.",
    "El contenido se verá en esta pestaña. Revísalo antes de abrir la copia. Tu trabajo actual se conserva hasta que decidas reemplazarlo.",
  ],
  verify: ["Check your download", "Comprueba tu descarga"],
  checkProtected: [
    "Find the password-protected .json file you just saved.",
    "Busca el archivo .json con contraseña que acabas de guardar.",
  ],
  checkPlain: [
    "Find the plain .json file you just saved.",
    "Busca el archivo .json sin contraseña que acabas de guardar.",
  ],
  checkHint: [
    "Choose it below to check every byte against this version. Homer won’t open or replace your move.",
    "Selecciónalo para comprobar si coincide exactamente con esta versión. Homer no abrirá ni reemplazará tu mudanza.",
  ],
  choose: ["Choose downloaded file", "Elegir el archivo descargado"],
  picker: ["Check a downloaded move", "Comprobar una mudanza descargada"],
  canceled: [
    "The browser can cancel a download. Until the file matches, keep this tab open. You can return through Files.",
    "El navegador puede cancelar la descarga. Mantén abierta la pestaña hasta comprobar que el archivo coincide. Puedes volver desde «Files» o «Archivos».",
  ],
  newCopy: ["Save a new copy", "Guardar una copia nueva"],
  verified: ["Download matches", "La descarga coincide"],
  exact: [
    "The file you selected matches this version of your move. Save again after any changes.",
    "El archivo elegido coincide con esta versión de tu mudanza. Vuelve a guardar si haces cambios.",
  ],
  separate: [
    "Keep the password separate. The file check can’t recover or confirm a forgotten password.",
    "Guarda la contraseña aparte. Comprobar el archivo no permite recuperar ni confirmar una contraseña olvidada.",
  ],
  readable: [
    "This download is readable without a password. Keep it somewhere private.",
    "Esta descarga se puede leer sin contraseña. Guárdala en un lugar privado.",
  ],
  leave: [
    "On a shared device, first keep and check a safe copy elsewhere. Then remove local downloads, clear this tab and end your session.",
    "En un equipo compartido, primero guarda una copia en otro lugar seguro y compruébala. Luego elimina las descargas locales, borra los datos de esta pestaña y cierra la sesión.",
  ],
  protecting: ["Protecting this copy…", "Protegiendo la copia…"],
  unlocking: ["Unlocking on this device…", "Desbloqueando en este dispositivo…"],
  checking: [
    "Checking this download on your device…",
    "Comprobando la descarga en tu dispositivo…",
  ],
  againToContinue: [
    "Enter your password again to continue.",
    "Vuelve a escribir la contraseña para continuar.",
  ],
  retryOpen: [
    "Finish the current edit, then choose Open a copy again.",
    "Termina de editar y vuelve a elegir «Abrir una copia».",
  ],
  accepted: [
    "Password accepted. This copy is now visible in this tab. Check its contents and source before opening.",
    "Contraseña aceptada. El contenido ya se ve en esta pestaña. Revisa los datos y su procedencia antes de abrir la copia.",
  ],
  opened: ["Move opened in this tab.", "Se abrió la mudanza en esta pestaña."],
  fallback: [
    "For a paper copy of a move, close the dialog and choose Files, then Print plan.",
    "Para imprimir tu mudanza, cierra esta ventana y elige «Files» y «Print plan».",
  ],
  editor: [
    "The saved-plan editor is in English. Your entries stay in their original language.",
    "El editor del plan está en inglés. Los datos que escribiste conservan su idioma.",
  ],
  previewTitle: ["Open this move?", "¿Abrir esta mudanza?"],
  openThis: ["Open this copy", "Abrir esta copia"],
  replace: ["Replace this tab", "Reemplazar los datos de esta pestaña"],
  replaceSetup: ["Replace setup", "Reemplazar los datos iniciales"],
  hold: ["Keep current work", "Conservar mi trabajo"],
  saveFirst: ["Save current move instead", "Guardar la mudanza actual"],
  needCheck: [
    "Your last download hasn’t been checked. Opening this file will end that check.",
    "No has comprobado la última descarga. Abrir este archivo cancelará esa comprobación.",
  ],
  discardSetup: [
    "Opening this file will clear the setup you started in this tab. Cancel to keep it.",
    "Si abres el archivo, perderás los datos iniciales que escribiste aquí. Cancela para conservarlos.",
  ],
  discardChanges: [
    "This replaces your move in memory, including unsaved changes. Cancel and save a copy first if needed.",
    "Perderás los cambios que no guardaste al reemplazar la mudanza de esta pestaña. Para conservarlos, cancela y guarda una copia primero.",
  ],
  discard: [
    "This replaces the move in memory. Your saved files will be unchanged.",
    "Se reemplazará la mudanza de esta pestaña. Tus archivos guardados seguirán igual.",
  ],
  keepFiles: [
    "Saved files will stay on your device.",
    "Los archivos guardados seguirán en el dispositivo.",
  ],
  newPlan: ["Start a new move?", "¿Empezar otra mudanza?"],
  clear: ["Clear this tab", "Borrar los datos de esta pestaña"],
  clearAction: [
    "Clear this tab & start over",
    "Borrar los datos de esta pestaña y empezar de nuevo",
  ],
  clearing: [
    "This clears the move and all its entries from this tab.",
    "Esto borra la mudanza y todos sus datos de esta pestaña.",
  ],
  lose: [
    "Unsaved changes will be lost. Cancel to save a copy first.",
    "Perderás los cambios sin guardar. Cancela para guardar una copia primero.",
  ],
  loseCheck: [
    "Clearing this tab also ends the unfinished download check.",
    "Al borrar los datos de esta pestaña también se cancelará la comprobación de la descarga.",
  ],
  exit: ["Exit example", "Salir del ejemplo"],
  exitPrompt: ["Exit example?", "¿Salir del ejemplo?"],
  exitDetail: [
    "Exit to your own setup. This clears the example, including any changes you made to it.",
    "Vuelve a tus datos iniciales. Esto borra el ejemplo y los cambios que le hiciste.",
  ],
  example: ["Fictional example", "Ejemplo ficticio"],
  real: ["Personal move", "Mudanza personal"],
  print: ["Print and calendar", "Impresión y calendario"],
  printNotice: [
    "Use these buttons for your move. The browser’s Print command on the main page gives a blank checklist. Options open in English. Printouts and exported calendars have no password. Turn off print headers and footers to hide the file path.",
    "Usa estos botones para imprimir tu mudanza. Al imprimir la página principal desde el navegador obtienes una lista en blanco. Las opciones se abren en inglés. Las hojas impresas y el calendario se leen sin contraseña. Desactiva el encabezado y el pie de página para ocultar la ruta del archivo.",
  ],
  plan: ["Print plan", "Imprimir el plan"],
  truck: ["Print truck checklist", "Imprimir la lista del camión"],
  blank: ["Print blank checklist", "Imprimir una lista en blanco"],
  calendar: ["Export calendar", "Exportar el calendario"],
  worksheets: ["Blank guides", "Guías en blanco"],
  paperTest: [
    "On a spare worksheet, type a word on a line and an X in a square. Save a copy and reopen it in the reader you’ll use. If either is missing, use paper. Keep filled copies private.",
    "En una hoja de prueba, escribe una palabra en una línea y una X en una casilla. Guarda una copia y vuelve a abrirla en el lector que vas a usar. Si falta algo, usa papel. Guarda las hojas llenas en privado.",
  ],
  phoneGuide: ["Phone guide · English + Spanish PDF", "Guía para el teléfono · PDF bilingüe"],
  publicRequested: [
    "Public PDF requested. Check your downloads. Your move stays in this tab.",
    "Se solicitó el PDF público. Revisa las descargas. Tu mudanza sigue en esta pestaña.",
  ],
  publicFailed: [
    "Couldn’t download this PDF. Try again or open Help at the truck.",
    "No se pudo descargar el PDF. Inténtalo otra vez o abre Ayuda en español.",
  ],
  help: ["How Homer works", "Cómo funciona Homer"],
  private: ["Private to this browser tab", "Solo en esta pestaña"],
  start: [
    "You can use this guide offline. There’s no login, tracking or background upload. It uses memory only. Reloading the page, closing this tab or putting the device to sleep can lose changes.",
    "Puedes usar la guía sin conexión. No hace falta una cuenta. No hay rastreo ni envíos automáticos. Si recargas la página, cierras la pestaña o el dispositivo entra en reposo, puedes perder los cambios.",
  ],
  scratch: [
    "Standalone checks and a search for help don’t save a move. Only entries you’ve added to your plan can go in a saved move.",
    "Las consultas independientes y las búsquedas de ayuda no guardan una mudanza. La copia solo incluye lo que hayas añadido a tu plan.",
  ],
  copyHelp: ["Keep a copy", "Conserva una copia"],
  how: [
    "Use Save copy regularly and before you leave. Check the downloaded file in this tab. Keep the HTML guide as well as your .json file.",
    "Pulsa «Save copy» o «Guardar copia» a menudo y antes de salir. Comprueba el archivo descargado en esta pestaña. Conserva tanto la guía HTML como tu archivo .json.",
  ],
  secure: [
    "Use a trusted device. Choose a unique password for your move and keep it separate. Homer can’t reset it. Anyone with a plain file can read it.",
    "Usa un dispositivo de confianza. Elige una contraseña única para tu mudanza y guárdala aparte. Homer no puede restablecerla. Cualquiera que tenga un archivo sin contraseña puede leerlo.",
  ],
  avoid: [
    "Leave out street addresses, access codes, financial accounts and sensitive personal information.",
    "No incluyas domicilios, códigos de acceso, datos bancarios ni otros datos personales delicados.",
  ],
  shared: ["Sharing a computer", "Si compartes el equipo"],
  old: [
    "Private browsing can leave downloaded files on the device. Clearing this tab does not erase downloads, printouts or copies in other places.",
    "Incluso en modo privado, las descargas pueden quedar en el equipo. Borrar los datos de esta pestaña no elimina las descargas, las hojas impresas ni las copias que tengas en otros lugares.",
  ],
  checks: ["What Homer checks", "Qué comprueba Homer"],
  bounds: [
    "Homer compares your entries. It doesn’t authenticate paperwork, verify a caller or guarantee a price or safe move. Check the full route with the regulator. Agency rules can change.",
    "Homer compara tus datos. No autentica documentos ni verifica quién llama. No puede garantizar el precio ni la seguridad de la mudanza. Confirma la ruta completa con el organismo regulador. Las normas pueden cambiar.",
  ],
  out: [
    "Official links open online in a new tab. Homer doesn’t send your entries with a link. The external site has its own privacy practices.",
    "Los enlaces oficiales se abren en otra pestaña y requieren internet. Homer no envía tus datos al abrir el enlace. Cada sitio tiene sus propias normas de privacidad.",
  ],
  refs: ["Quick references", "Enlaces útiles"],
  wa: ["Washington UTC · hiring a mover", "UTC de Washington · contratar una empresa"],
  federal: ["FMCSA · selecting a mover", "FMCSA · elegir una empresa"],
  complaints: ["FMCSA · complaints & claims", "FMCSA · quejas y reclamaciones"],
  curb: ["Seattle DOT · temporary no parking", "Seattle DOT · prohibición temporal de estacionar"],
  containerLink: ["Seattle DOT · storage containers", "Seattle DOT · contenedores"],
  utilities: ["Seattle utilities", "Servicios públicos de Seattle"],
  reuse: ["King County reuse & recycling", "Reutilización y reciclaje en King County"],
  mail: ["Mail & address changes", "Correo y cambio de dirección"],
  credits: [
    "Seattle edition · December 2026. Planning aid only. Check original terms and applicable deadlines.",
    "Edición de Seattle · diciembre de 2026. Guía de planificación. Consulta los términos originales y los plazos aplicables.",
  ],
  compare: ["Check before replacing", "Antes de reemplazar los datos"],
  source: [
    "Confirm where this file came from. Homer checks its format. It can’t verify the author, the original paperwork or a caller.",
    "Confirma de dónde viene el archivo. Homer comprueba el formato, pero no puede verificar quién lo creó, los documentos originales ni quién llama.",
  ],
  selected: ["File you chose", "Archivo elegido"],
  current: ["Open in this tab", "En esta pestaña"],
  different: ["Differences in this summary", "Diferencias en el resumen"],
  more: ["Other figures", "Otros datos"],
  equal: [
    "The values below look the same. Other information may differ.",
    "Los valores de abajo parecen iguales. Puede haber otros datos distintos.",
  ],
  limit: [
    "This summary can’t tell which copy is newer. Opening replaces the current work. It doesn’t merge the two.",
    "Este resumen no indica qué copia es más reciente. Al abrirla se reemplaza el trabajo actual. Los datos de las dos copias no se combinan.",
  ],
  details: ["Check the file details", "Revisar los detalles del archivo en inglés"],
  type: ["Type of move", "Tipo de mudanza"],
  route: ["Route", "Ruta"],
  newCity: ["Destination open", "Destino sin indicar"],
  oldCity: ["Origin open", "Origen sin indicar"],
  method: ["Moving plan", "Cómo te mudas"],
  professional: ["Hire movers", "Contratar una empresa"],
  self_move: ["Move myself", "Por mi cuenta"],
  rental: ["Rent a truck", "Alquilar un camión"],
  container: ["Use a container", "Usar un contenedor"],
  stage: ["Stage", "Etapa"],
  planning: ["Planning", "Planificación"],
  pickup: ["Pickup", "Recogida"],
  transit: ["On the way", "En camino"],
  delivery: ["Delivery", "Entrega"],
  closed: ["At home", "En casa"],
  dateOpen: ["Date open", "Fecha pendiente"],
  onOffer: ["on offer", "según la oferta"],
  offers: ["Offers", "Ofertas"],
  choice: ["Chosen offer", "Oferta elegida"],
  noSelection: ["None selected", "Ninguna"],
  noAmount: ["Amount open", "Importe sin indicar"],
  pieces: ["Pieces", "Unidades del inventario"],
  issues: ["Open issues", "Problemas sin resolver"],
  extra: ["Extra requested", "Importe adicional solicitado"],
  followUp: ["Requests needing follow-up", "Solicitudes por revisar"],
  requestDifference: [
    "First difference in amounts or statuses by charge number",
    "Primera diferencia de importe o estado por número de cargo",
  ],
  requestOpen: ["Open", "Pendiente"],
  requestSubmitted: ["Submitted", "Presentado"],
  requestResolved: ["Resolved", "Resuelto"],
  requestCheck: ["Check status", "Revisar estado"],
  requestCaution: [
    "This history can include repeated or resolved requests. These totals can’t tell you what you owe.",
    "El historial puede incluir solicitudes repetidas o ya resueltas. Estos totales no indican cuánto debes.",
  ],
  requestNumbers: [
    "Charge numbers can change after a deletion. The same number can refer to different requests in two copies.",
    "Los números de cargo pueden cambiar al borrar un registro. El mismo número puede indicar solicitudes distintas en dos copias.",
  ],
  paid: ["Net paid after refunds", "Pago neto tras reembolsos"],
  costs: ["Other expenses", "Otros gastos"],
  entries: ["Ledger entries", "Registros de dinero"],
  crewLogs: ["Crew logs", "Registros de la cuadrilla"],
  pendingLogs: ["Unfinished crew logs", "Registros de la cuadrilla sin terminar"],
  options: ["Cost options", "Opciones de gastos"],
  leads: ["Prospective companies", "Empresas candidatas"],
  groups: ["Group counts", "Recuentos por grupos"],
  labels: ["Sticker lists", "Listas de etiquetas"],
  offLoad: ["Off the load", "Fuera de la carga"],
  personal: ["Brought home separately", "Llevadas a casa por separado"],
  separateCount: ["Personal checks and corrections", "Comprobaciones y correcciones personales"],
  mailReview: ["Mail steps reviewed", "Pasos revisados para el correo"],
  oldService: ["Utility dates · old home", "Servicios · vivienda anterior"],
  newService: ["Utility dates · new home", "Servicios · vivienda nueva"],
  reviewed: ["Marked done in the copy", "Marcado como hecho en la copia"],
  work: ["Booking records", "Registros de reservas"],
  rooms: ["Room records", "Registros de habitaciones"],
  companies: ["Company checks", "Comprobaciones de empresas"],
  visits: ["Rental walkthroughs", "Inspecciones de alquiler"],
  deliveryReports: ["Delivery reports", "Informes de entrega"],
  problems: [
    "Check original paperwork and independent contacts before paying or handing anything over.",
    "Comprueba los documentos originales y llama a contactos independientes antes de pagar o entregar tus cosas.",
  ],
  m0: [
    "The office disputed the offer or payee.",
    "La oficina negó la oferta o no reconoció al destinatario del pago.",
  ],
  m1: [
    "The recorded authority was inactive or restricted.",
    "El permiso registrado estaba inactivo o tenía restricciones.",
  ],
  m2: ["The phone numbers differed.", "Los números de teléfono eran distintos."],
  m3: [
    "The role differed from the registered service.",
    "La función indicada difería del servicio autorizado.",
  ],
  m4: [
    "Review a difference in the company record.",
    "Revisa una discrepancia en los datos de la empresa.",
  ],
  m5: [
    "Check how the offer differs from the earlier contact.",
    "Comprueba en qué difiere la oferta de lo dicho en el contacto anterior.",
  ],
  other: [
    "Check the original record independently.",
    "Comprueba el registro original por tu cuenta.",
  ],
  moreWarnings: [
    "Check all offers in Movers, including earlier ones.",
    "Revisa todas las ofertas en «Movers», incluidas las anteriores.",
  ],
  separateProblem: [
    "Pickup and delivery disagree. Review the separate line first.",
    "La recogida y la entrega no coinciden. Revisa primero lo que llevaste por separado.",
  ],
  oldUtility: [
    "The earlier joint utility reminder leaves both homes to check separately.",
    "El aviso anterior agrupaba los servicios. Revisa cada vivienda por separado.",
  ],
  utility: [
    "Confirm actual service dates. A reminder does not start or stop service.",
    "Confirma las fechas con el proveedor. El aviso no activa ni cancela el servicio.",
  ],
  visitsReview: [
    "Review rental notes against your signed paperwork. Photos are separate.",
    "Compara las notas del alquiler con los documentos firmados. Las fotos van aparte.",
  ],
  reportReview: [
    "Check delivery reports, dates and the steps still open. Opening a file sends nothing.",
    "Revisa los informes de entrega, las fechas y los pasos pendientes. Abrir un archivo no envía nada.",
  ],
  costReview: [
    "Recheck imported prices, coverage and sources before comparing options.",
    "Vuelve a comprobar precios, cobertura y fuentes antes de comparar opciones.",
  ],
};
const failures = {
  badPhoneList: [
    "Choose a complete protected inventory list. Keep the original on your phone.",
    "Elige una lista de pertenencias protegida y completa. Conserva la original en el teléfono.",
  ],
  noCrypto: [
    "This browser can’t protect or unlock a file here. Try the latest guide in a browser with Web Crypto.",
    "Este navegador no permite proteger ni desbloquear archivos aquí. Prueba la guía actual en un navegador con Web Crypto.",
  ],
  noFeature: [
    "This browser can’t protect or unlock a copy here. Open this guide in a browser with Web Crypto.",
    "Este navegador no permite proteger ni desbloquear copias aquí. Abre la guía en un navegador con Web Crypto.",
  ],
  wrong: [
    "Couldn’t unlock this copy. Check the password or choose another file.",
    "No se pudo desbloquear esta copia. Revisa la contraseña o elige otro archivo.",
  ],
  incomplete: [
    "Choose a complete Homer Seattle JSON copy. The move inside can be up to 3 MB.",
    "Elige una copia JSON completa de Homer Seattle. La mudanza puede ocupar hasta 3 MB.",
  ],
  size: [
    "Choose a complete Seattle copy. The move inside can be up to 3 MB.",
    "Elige una copia completa de la guía de Seattle. La mudanza puede ocupar hasta 3 MB.",
  ],
  format: [
    "Choose a complete .json file from this version of Homer. Your work is unchanged.",
    "Elige un archivo .json completo de esta versión de Homer. Tu trabajo sigue igual.",
  ],
  length: [
    "Use 15 to 256 characters on one line. Spaces, accents and capitalization count.",
    "Usa de 15 a 256 caracteres en una sola línea. Los espacios, los acentos y las mayúsculas cuentan.",
  ],
  repeat: [
    "Those passwords don’t match. Enter the same password twice.",
    "Las contraseñas no coinciden. Escribe la misma contraseña dos veces.",
  ],
  protection: [
    "Couldn’t protect this copy. Nothing was downloaded. Keep this tab open and try again.",
    "No se pudo proteger la copia. No se descargó nada. Mantén abierta esta pestaña y vuelve a intentarlo.",
  ],
  mismatch: [
    "That file doesn’t match this download. Check the latest saved file, or save a new copy. Your move is unchanged.",
    "Ese archivo no coincide con esta descarga. Comprueba el último archivo guardado o guarda otra copia. Tu mudanza sigue igual.",
  ],
  notRead: [
    "Couldn’t read that file. Choose a local download or save again.",
    "No se pudo leer el archivo. Elige una descarga local o vuelve a guardar.",
  ],
  badRead: [
    "Couldn’t read the file. Choose a local download.",
    "No se pudo leer el archivo. Elige una descarga local.",
  ],
  changed: [
    "The file changed while opening. Choose it again.",
    "El archivo cambió mientras se abría. Vuelve a elegirlo.",
  ],
  stale: [
    "Save this version before checking a download.",
    "Guarda esta versión antes de comprobar la descarga.",
  ],
  chooseAgain: ["Choose how to save this copy.", "Elige cómo guardar esta copia."],
  prepareAgain: ["Prepare the copy again.", "Vuelve a preparar la copia."],
  downloadFailed: [
    "Couldn’t download this file. Keep the tab open. Check your download settings and save again.",
    "No se pudo descargar el archivo. Mantén la pestaña abierta. Revisa la configuración de descargas y vuelve a guardar.",
  ],
  changedTab: [
    "Your work changed. Close this review and choose the file again.",
    "Tu trabajo cambió. Cierra esta revisión y vuelve a elegir el archivo.",
  ],
  cancelled: [
    "That action didn’t finish. Your work is unchanged. Keep this tab open and try again.",
    "La acción no se completó. Tu trabajo sigue igual. Mantén la pestaña abierta y vuelve a intentarlo.",
  ],
};
export const language = (value) => (value === "es" ? "es" : "en");
const line = (words, lang) => words[language(lang) === "es" ? 1 : 0];
export const text = (lang) => (key) => line(labels[key] ?? failures[key], lang);
export function failure(key) {
  return new Error(failures[key][0]);
}
const known = new Map(Object.entries(failures).map(([key, [en]]) => [en, key]));
// Recognize public messages only. A parser or platform error may include
// part of a file path, password or private record. Do not display it.
export const issue = (error, fallback = "cancelled") => known.get(error?.message) ?? fallback;

const screens = new WeakMap();
export function screen(base, lang, make) {
  screens.set(base, make);
  return translate(base, lang);
}
// Translation keeps the same step. It cannot make a prepared copy
// usable again or initiate a picker, a download or a file operation.
export function translate(step, lang) {
  const draw = screens.get(step);
  if (!draw) throw failure("cancelled");
  const locale = language(lang);
  return Object.assign(step, draw(text(locale), locale), { fileLang: locale });
}
