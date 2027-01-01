// Public renter guidance. See docs/architecture/housing-help.md for
// source checks, conflicting hours and scope. No household input.
// Pairs are [English, Spanish]. Resources add the URL and, when available,
// its Spanish counterpart. Contacts start with the printable phone number.
export const words = {
  title: ["Rent and housing help", "Ayuda con el alquiler y la vivienda"],
  area: ["Seattle and King County, Washington", "Seattle y King County, Washington"],
  action: ["What do you need?", "¿Qué necesitas?"],
  purpose: [
    "Choose by the rental’s location. Seattle programs apply within the city.",
    "Elige según dónde esté la vivienda. Los programas de Seattle son para viviendas dentro de la ciudad.",
  ],
  all: ["All housing help", "Toda la ayuda de vivienda"],
  noData: [
    "No forms here. Keep your papers and personal information with you.",
    "Aquí no hay formularios. Conserva tus documentos y tus datos personales.",
  ],
  note: [
    "Ask the service to confirm what applies and what’s available. This guide can’t give legal advice or apply for you.",
    "Confirma los requisitos y la disponibilidad con cada servicio. Esta guía no da asesoría legal ni presenta solicitudes.",
  ],
  check: [
    "Information checked December 29, 2026",
    "Información revisada el 29 de diciembre de 2026",
  ],
  language: ["Español", "English"],
  close: ["Close", "Cerrar"],
  print: ["Print both languages", "Imprimir en ambos idiomas"],
  script: ["What to ask", "Qué preguntar"],
  referral: ["Need local help?", "¿Necesitas ayuda local?"],
  phoneHours: [
    "211 offers live calls Monday to Friday, 9 am to 5 pm Pacific, except holidays. Ask for an interpreter.",
    "El 211 atiende llamadas de lunes a viernes de 9 a 17 h del Pacífico, salvo días festivos. Pide intérprete.",
  ],
  interpreter: ["For Spanish, you can say", "Para pedir intérprete puedes decir en inglés"],
  interpreterLine: ["Spanish interpreter, please.", "Spanish interpreter, please."],
  links: ["Check with the source", "Consulta la fuente"],
  online: [
    "Web links need a connection and open a new tab.",
    "Los enlaces necesitan conexión y abren otra pestaña.",
  ],
  english: ["In English", "En inglés"],
  daily: [
    "Try the family line each day you need it. Space isn’t guaranteed. Live 211 help is on weekdays, except holidays.",
    "Llama a la línea familiar cada día que lo necesites. No se garantiza espacio. El 211 atiende de lunes a viernes, salvo festivos.",
  ],
  scopeWA: ["Washington State", "Estado de Washington"],
  scopeKing: ["King County", "King County"],
  scopeCity: ["City of Seattle", "Ciudad de Seattle"],
  scopeBoth: ["Washington State and Seattle", "Estado de Washington y Seattle"],
  scopeUS: ["United States", "Estados Unidos"],
  scopeNotice: ["King County, including Seattle", "King County, incluido Seattle"],
  reminder: [
    "Using a shared phone? A call or web visit may appear in its history.",
    "¿Usas un teléfono compartido? Una llamada o visita web puede aparecer en el historial.",
  ],
  showCourt: ["Check court papers", "Revisar documentos judiciales"],
  quick: [
    "For a summons, call for legal screening now. Read the response and hearing dates.",
    "Si tienes un citatorio, llama ya para pedir ayuda legal. Revisa las fechas de respuesta y audiencia.",
  ],
  by: ["Homer · A local guide", "Homer · Guía local"],
  external: ["Opens in a new tab", "Se abre en otra pestaña"],
  sheet: ["Share or print a blank handout", "Compartir o imprimir una hoja en blanco"],
  sheetHint: [
    "English and Spanish, one side each. No personal details.",
    "Un lado en español y el otro en inglés. Sin datos personales.",
  ],
  sheetLabel: ["Rent help in English and Spanish", "Ayuda de vivienda en inglés y español"],
  sheetMissing: [
    "The handout is missing here. You can still use these numbers.",
    "Falta la hoja. Puedes usar estos teléfonos.",
  ],
  inBrowser: [
    "Web links open outside Homer and need a connection.",
    "Los enlaces se abren fuera de Homer y requieren conexión.",
  ],
  download: ["Download a bilingual handout (PDF)", "Descargar la hoja bilingüe (PDF)"],
  downloaded: [
    "Check your downloads for the two-page handout. You can also print this page.",
    "Busca la hoja de dos páginas en tus descargas. También puedes imprimir esta página.",
  ],
};

export const phones = {
  screening: ["1-855-657-8387", "Eviction Defense Screening", "Defensa contra desalojos"],
  family: ["206-245-1026", "Families with children", "Familias con menores"],
  youth: ["1-800-495-7802", "YouthCare · Young people", "YouthCare · Jóvenes"],
  referral: ["211", "Local referrals and interpreters", "Recursos locales e intérpretes"],
  backup: ["1-877-211-9274", "If 211 won’t connect", "Si no puedes llamar al 211"],
  city: ["206-684-5700", "Renting in Seattle Helpline", "Línea para inquilinos de Seattle"],
};

export const resources = {
  state: [
    "Washington Law Help · Respond to an eviction lawsuit",
    "Washington Law Help · Responder a la demanda",
    "https://www.washingtonlawhelp.org/en/respond-eviction-lawsuit",
    "https://www.washingtonlawhelp.org/es/respondiendo-una-demanda-de-desalojo",
  ],
  shelter: [
    "King County Regional Homelessness Authority · Shelter and services",
    "Autoridad Regional de King County · Refugios y servicios",
    "https://kcrha.org/find-services/for-people-experiencing-homelessness/",
  ],
  weather: [
    "KCRHA · Severe weather shelters",
    "KCRHA · Refugios por clima extremo",
    "https://kcrha.org/severe-weather-shelter/",
  ],
  family: [
    "Mary’s Place · Family shelter",
    "Mary’s Place · Refugio para familias",
    "https://www.marysplaceseattle.org/get-help",
  ],
  youth: [
    "YouthCare · Youth services",
    "YouthCare · Servicios para jóvenes",
    "https://youthcare.org/contact/",
  ],
  seattle: [
    "Renting in Seattle · Notices from a landlord",
    "Renting in Seattle · Avisos del propietario",
    "https://www.seattle.gov/rentinginseattle/renters/managing-the-rental-relationship/receiving-notice-from-your-landlord",
  ],
  county: [
    "King County · Legal help and housing",
    "King County · Ayuda legal y de vivienda",
    "https://kingcounty.gov/en/dept/dchs/human-social-services/housing-homeless-services/homeowners-renter-resources",
  ],
  intake: [
    "United Way of King County · Rent intake and status",
    "United Way of King County · Inscripción y estado de la solicitud",
    "https://www.uwkc.org/renthelp/",
  ],
  increase: [
    "Seattle · Economic Displacement Relocation Assistance (EDRA)",
    "Seattle · Ayuda por desplazamiento económico (EDRA)",
    "https://www.seattle.gov/rentinginseattle/renters/moving-out/economic-displacement-relocation-assistance/edra-application",
  ],
  terms: [
    "Seattle · EDRA application and requirements (PDF)",
    "Seattle · Solicitud y requisitos de EDRA (PDF)",
    "https://www.seattle.gov/a/130804",
  ],
  development: [
    "Seattle · Tenant Relocation Assistance Ordinance (TRAO)",
    "Seattle · Ordenanza de ayuda para reubicación (TRAO)",
    "https://seattle.gov/construction-and-inspections/codes/codes-we-enforce-%28a-z%29/tenant-relocation-assistance-ordinance",
  ],
  charges: [
    "Washington · RCW 59.18.610",
    "Washington · RCW 59.18.610",
    "https://app.leg.wa.gov/RCW/default.aspx?cite=59.18.610",
  ],
  city: [
    "Seattle · Move-in charges",
    "Seattle · Gastos de entrada",
    "https://seattle.gov/construction-and-inspections/codes/common-code-questions/move-in-charges",
  ],
  listing: [
    "FTC · Check a rental listing",
    "FTC · Revisar un anuncio de alquiler",
    "https://consumer.ftc.gov/articles/rental-listing-scams",
    "https://consumidor.ftc.gov/articulos/estafas-de-listados-de-propiedades-en-alquiler",
  ],
  recovery: [
    "FTC · After a scam",
    "FTC · Qué hacer tras una estafa",
    "https://consumer.ftc.gov/articles/what-do-if-you-were-scammed",
    "https://consumidor.ftc.gov/articulos/que-hacer-si-lo-estafaron",
  ],
  hours: [
    "Crisis Connections · 211 hours and languages",
    "Crisis Connections · Horario e idiomas del 211",
    "https://crisisconnections.org/programs/211-basic-needs-resources/",
  ],
  statewide: [
    "Washington 211 · Find local help",
    "Washington 211 · Ayuda local",
    "https://wa211.org/",
  ],
  writ: [
    "Washington Law Help · Writ and belongings",
    "Washington Law Help · Orden de restitución y pertenencias",
    "https://www.washingtonlawhelp.org/en/i-received-writ-restitution",
    "https://www.washingtonlawhelp.org/es/recibi-una-orden-judicial-de-restitucion",
  ],
  storage: [
    "Washington · RCW 59.18.312 on storage after a writ",
    "Washington · RCW 59.18.312 sobre el almacenamiento tras una orden de restitución",
    "https://app.leg.wa.gov/RCW/default.aspx?cite=59.18.312",
  ],
  lockout: [
    "Washington Law Help · Lockouts and utility shutoffs",
    "Washington Law Help · Cierre de la vivienda o corte de servicios",
    "https://www.washingtonlawhelp.org/en/illegal-lock-outs-and-utility-shut-offs",
    "https://www.washingtonlawhelp.org/es/cierres-de-puertas-y-cortes-de-servicios-publicos-ilegales",
  ],
};

export const topics = [
  {
    key: "court",
    scope: "scopeWA",
    title: ["Eviction court papers", "Documentos judiciales de desalojo"],
    summary: [
      "Eviction Summons and Complaint, hearing or court order",
      "Citatorio y demanda, audiencia u orden judicial",
    ],
    lead: [
      "Find the response deadline and any hearing date now. For an eviction Summons and Complaint, call the state line right away to see if you qualify for a free lawyer. A writ has its own deadline for requesting storage.",
      "Busca ya el plazo de respuesta y la fecha de audiencia. Si recibiste un citatorio y demanda de desalojo, llama de inmediato a la línea estatal para saber si puedes recibir asistencia legal gratuita. Una orden de restitución tiene otro plazo para pedir que guarden tus cosas.",
    ],
    contacts: ["screening"],
    detail: [
      [
        "Look for “Eviction Summons” or “Unlawful Detainer.” Keep every page. A phone call, request for a lawyer or rent application does not count as a response to the court papers.",
        "Busca las palabras «Eviction Summons» o «Unlawful Detainer». Guarda todas las hojas. Llamar, pedir un abogado o solicitar ayuda para la renta no cuenta como respuesta a los documentos judiciales.",
      ],
      [
        "Ask how to deliver a Notice of Appearance on time. Follow the summons instructions. Check the Order to Show Cause and attend the hearing even if you’re still waiting for help. If a date passed or there’s an order, seek legal help now.",
        "Pregunta cómo entregar a tiempo el Aviso de Comparecencia (Notice of Appearance). Sigue las instrucciones del citatorio. Revisa la orden de la audiencia (Order to Show Cause) y asiste a la audiencia aunque sigas esperando ayuda. Si pasó una fecha o recibiste una orden judicial, pide ayuda legal ya.",
      ],
      [
        "Does the paper say Writ of Restitution? Read the date and time to leave. Need storage? Look for the sheriff’s form now. Washington’s rule generally requires serving a written request on the landlord or their representative no later than three days after service of the writ to require storage.",
        "¿El documento dice Writ of Restitution (orden de restitución)? Revisa la fecha y hora de salida. Si necesitas que guarden tus cosas, busca ya el formulario del alguacil. En general, para exigirlo en Washington debes entregar una solicitud escrita al propietario o a su representante a más tardar tres días después de la notificación de esa orden.",
      ],
      [
        "Ask a legal helper today about proper delivery, proof, moving and storage costs, recovery deadlines and exceptions for disability. Use the writ instructions only for a writ. This guide makes no request.",
        "Consulta hoy con un servicio legal cómo entregar la solicitud y guardar prueba. Pregunta por los costos de traslado y almacenaje, los plazos para recuperar tus cosas y las excepciones por discapacidad. Estas instrucciones solo son para la orden de restitución. La guía no envía solicitudes.",
      ],
      [
        "In King County, ask for the Housing Justice Project. The county’s legal help page lists the service.",
        "En King County, pregunta por el Housing Justice Project. Está en la página de ayuda legal del condado.",
      ],
    ],
    script: [
      "I have eviction papers. What do I need to send, to whom and by when? What about the hearing or a storage request?",
      "Recibí documentos de desalojo. ¿Qué debo enviar, a quién y para cuándo? ¿Qué hago con la audiencia o una solicitud de almacenaje?",
    ],
    resources: ["state", "writ", "storage", "county"],
    paper: [
      "Eviction Summons and Complaint? Call for legal screening now. Read the response date and attend any hearing. A call won’t answer the summons. Writ of Restitution? Ask about storage today.",
      "¿Citatorio y demanda? Llama ya para pedir ayuda legal. Revisa el plazo y asiste a la audiencia. Llamar no es responder. ¿Orden de restitución? Pregunta hoy por el almacenaje.",
    ],
  },
  {
    key: "shelter",
    scope: "scopeKing",
    title: ["A place to sleep tonight", "Un lugar para dormir esta noche"],
    summary: [
      "Shelter for a family, an adult or a young person",
      "Refugio para familias, personas adultas o jóvenes",
    ],
    lead: [
      "Families with children who have nowhere to stay or are fleeing violence can call the family line for same-day shelter. Call each day you need a place. Beds depend on availability.",
      "Las familias con menores que no tienen dónde quedarse o huyen de la violencia pueden llamar a la línea de refugio familiar para ese día. Llama cada día que lo necesites. Los cupos son limitados.",
    ],
    contacts: ["family", "referral", "backup", "youth"],
    detail: [
      [
        "Adults can ask 211 about shelter. Young people can also contact YouthCare. Tell the operator what language you need.",
        "Las personas adultas pueden pedir al 211 información sobre refugios. Los jóvenes también pueden llamar a YouthCare. Indica en qué idioma necesitas ayuda.",
      ],
      [
        "Check the regional listings for severe weather, including the dates. Confirm space, intake time and who can stay before traveling.",
        "Revisa las fechas del directorio regional de refugios por clima extremo. Confirma el espacio disponible, el horario de ingreso y a quién aceptan antes de ir.",
      ],
    ],
    script: [
      "Is there a place for us tonight? How do we get in? What should we try if it’s full?",
      "¿Hay lugar para nosotros esta noche? ¿Cómo se ingresa? Si está lleno, ¿qué otra opción hay?",
    ],
    resources: ["shelter", "weather", "family", "youth"],
    paper: [
      "Families with children can call the family line each day they need shelter. Adults can ask 211. Youth can call YouthCare. Space isn’t guaranteed. Confirm before traveling.",
      "Con menores, llama a la línea familiar cada día que necesites refugio. Las personas adultas pueden llamar al 211 y los jóvenes a YouthCare. No hay cupos garantizados. Confirma antes de ir.",
    ],
  },
  {
    key: "notice",
    scope: "scopeNotice",
    title: ["Landlord notice or lockout", "Aviso del propietario o acceso negado"],
    summary: [
      "Pay or vacate, tenancy ending, locked out or services cut off",
      "Pagar o desocupar, fin del contrato, cambio de cerradura o corte de servicios",
    ],
    lead: [
      "Landlord locked you out or cut services to force you to leave? Seek legal help immediately. If you received a notice, keep the envelope, date and every page. Ask for a review now.",
      "¿El propietario te impide entrar o cortó servicios para obligarte a irte? Busca ayuda legal de inmediato. Si hay un aviso, guarda el sobre, la fecha y todas las hojas. Pide que lo revisen ya.",
    ],
    contacts: ["city", "referral", "backup"],
    detail: [
      [
        "If the rental is in Seattle, the city helpline can review the notice. Anywhere in King County, call 211 for local legal referrals. Ask about the Housing Justice Project if you face eviction.",
        "Si la vivienda está en Seattle, la línea municipal puede revisar el aviso. En todo King County, llama al 211 para buscar ayuda legal. Pregunta por el Housing Justice Project si enfrentas un desalojo.",
      ],
      [
        "Check for a court order. Tell a legal helper what happened, when and whether you still live there. Washington Law Help has separate information about entry and utility cutoffs.",
        "Verifica si hay una orden judicial. Indica al servicio legal qué pasó, cuándo y si sigues viviendo allí. Washington Law Help explica qué hacer si te niegan el acceso o cortan los servicios.",
      ],
      [
        "Also received an eviction summons or a court date? Use the court route immediately. Keep the notice and the court papers separate.",
        "¿También recibiste un citatorio de desalojo o fecha de audiencia? Revisa ya la ayuda para documentos judiciales. Guarda por separado el aviso y los documentos judiciales.",
      ],
    ],
    script: [
      "My landlord wants me out. Can you help me check my access, review any notice and find the dates that matter?",
      "El propietario quiere que me vaya. ¿Me ayudan a ver si puedo entrar, revisar los avisos y saber cuáles son los plazos?",
    ],
    resources: ["seattle", "lockout", "county"],
    paper: [
      "Locked out by a landlord? Seek legal help now. Keep notices and dates. Seattle’s helpline reviews notices for city rentals. Call 211 for King County legal referrals. Check for court papers.",
      "¿El propietario te impide entrar? Pide ayuda legal ya. Guarda avisos y fechas. Para alquileres en Seattle pide revisión a la ciudad. En King County llama al 211. Busca también papeles judiciales.",
    ],
  },
  {
    key: "arrears",
    scope: "scopeKing",
    title: ["Behind on rent", "Alquiler atrasado"],
    summary: ["Unpaid rent where you live now", "Renta pendiente en tu vivienda actual"],
    lead: [
      "United Way of King County has an intake form for unpaid rent at your current home. Call 211 for help with the form, including interpretation.",
      "United Way of King County tiene un formulario de inscripción para deudas de alquiler de tu vivienda actual. Llama al 211 para pedir ayuda con el formulario, incluso un intérprete.",
    ],
    contacts: ["referral", "backup"],
    detail: [
      [
        "Intake puts you in a random selection process. Keep the record ID. If selected, watch for an email with application steps. Income limits and landlord participation matter. Funding and timing are uncertain.",
        "La inscripción te incluye en un proceso de selección al azar. Guarda el número de registro. Si te eligen, revisa el correo para saber cómo solicitar la ayuda. Hay límites de ingresos y el propietario debe participar. Los fondos y los plazos son inciertos.",
      ],
      [
        "This program excludes a previous address and new move-in costs. Ask 211 about other options. If you have court papers, handle them right away while you seek help with rent.",
        "El programa excluye deudas de otra vivienda y gastos de entrada. Pregunta al 211 por otras opciones. Si tienes documentos judiciales, atiéndelos de inmediato mientras buscas ayuda con la renta.",
      ],
    ],
    script: [
      "I’m behind on rent at my current home. Can you help me start or check my intake? What other resources are available now?",
      "Debo renta en mi vivienda actual. ¿Me ayudan a inscribirme o a revisar mi inscripción? ¿Qué otros recursos hay ahora?",
    ],
    resources: ["intake", "county"],
    paper: [
      "Ask 211 about United Way of King County intake for rent owed where you live now. Selection and payment are uncertain. It excludes new move-in costs and old addresses.",
      "Pregunta al 211 por la inscripción de United Way of King County para deuda de renta en tu vivienda actual. No se garantizan fondos. Se excluyen gastos de entrada y deudas de otra vivienda.",
    ],
  },
  {
    key: "increase",
    scope: "scopeCity",
    title: ["Moving after a rent increase", "Mudanza por aumento de alquiler"],
    summary: [
      "Seattle relocation help after a cost increase · EDRA",
      "Ayuda de Seattle por aumento del costo de vivienda · EDRA",
    ],
    lead: [
      "Before the increase takes effect, call Seattle about EDRA. Ask before giving notice or deciding to leave. The City checks household income and whether housing costs rose at least 10% in 12 months, including combined increases.",
      "Antes de que entre en vigor el aumento, llama a Seattle y pregunta por EDRA. Consulta antes de dar aviso o decidir mudarte. La ciudad revisa los ingresos del hogar y si el costo de la vivienda subió al menos un 10 % en 12 meses, incluso por varios aumentos.",
    ],
    contacts: ["city"],
    detail: [
      [
        "The City’s application calls for written notice to your landlord of your move-out date before the increase takes effect. Ask about this first, even if the EDRA notice was missing. Applying doesn’t guarantee payment.",
        "La solicitud municipal indica que debes avisar al propietario por escrito de la fecha de salida antes de que entre en vigor el aumento. Pregunta por eso primero, incluso si falta el aviso de EDRA. Solicitar ayuda no garantiza el pago.",
      ],
      [
        "The application has a separate clock. Seattle lists the later of 180 days after receiving the EDRA cost-increase notice or 60 days after the increase takes effect. If unsure or late, contact the City now.",
        "La solicitud tiene otro plazo. Seattle indica que vale la fecha que ocurra más tarde entre 180 días tras recibir el aviso de aumento de EDRA y 60 días tras entrar en vigor el aumento. Si tienes dudas o pasó el plazo, comunícate ya con la ciudad.",
      ],
      [
        "Gather the lease or cost records, increase notices, income records and proof of any notice you gave. Ask about alternatives for missing papers, a mailed application and repayment if plans change.",
        "Reúne el contrato o los comprobantes de gastos, avisos de aumento, constancias de ingresos y pruebas de avisos que diste. Pregunta qué hacer si faltan documentos, cómo recibir la solicitud por correo y si debes devolver dinero al cambiar de planes.",
      ],
    ],
    script: [
      "Can we review the increases together? Which written notice is needed, and what are my separate deadlines?",
      "¿Podemos revisar juntos los aumentos? ¿Qué aviso escrito hace falta y cuáles son los distintos plazos?",
    ],
    resources: ["increase", "terms"],
    paper: [
      "Ask Seattle about EDRA before an increase takes effect and before giving notice. A combined housing cost increase of 10% or more in 12 months may qualify. Ask about income limits, written notice and the separate filing date.",
      "Pregunta a Seattle por EDRA antes del aumento y antes de dar aviso. ¿El costo total de vivienda subirá un 10 % o más en 12 meses? Consulta los límites de ingresos, el aviso escrito y el plazo para solicitar.",
    ],
  },
  {
    key: "building",
    scope: "scopeCity",
    title: ["The building will change", "Cambios en el edificio"],
    summary: [
      "Demolition, major renovation, conversion or lost rent restrictions · TRAO",
      "Demolición, obras mayores, cambio de uso o eliminación de límites de renta · TRAO",
    ],
    lead: [
      "Seattle lists 30 days from delivery of the tenant relocation packet to apply for funds. Keep the packet and the date you got it. Call promptly if it’s missing or time may have passed.",
      "Seattle da 30 días desde la entrega del paquete de reubicación del inquilino para solicitar fondos. Guarda el paquete y la fecha de entrega. Llama cuanto antes si falta o si quizá pasó el plazo.",
    ],
    contacts: ["city"],
    detail: [
      [
        "Ask about the Tenant Relocation Assistance Ordinance (TRAO) if a project or the removal of rent or income restrictions may force you out. Ask if a license is required and whether your household meets the income rules for funds.",
        "Pregunta por la ordenanza de reubicación de inquilinos (TRAO) si un proyecto o la eliminación de límites de renta o ingresos puede obligarte a salir. Averigua si se requiere licencia y si tu hogar cumple los requisitos de ingresos para recibir fondos.",
      ],
      [
        "A rent increase letter and the tenant packet can have different deadlines. If you got both, keep both and ask about each separately.",
        "Una carta de aumento y el paquete de reubicación pueden tener plazos distintos. Si recibiste ambos, guárdalos y pregunta por cada uno por separado.",
      ],
    ],
    script: [
      "Do I need a tenant packet? When was it delivered, how do I apply and how can I confirm you received it?",
      "¿Necesito el paquete de reubicación? ¿Cuándo se entregó, cómo solicito ayuda y cómo confirmo que llegó mi solicitud?",
    ],
    resources: ["development"],
    paper: [
      "Ask Seattle about TRAO for demolition, major work or a change in use. The City lists 30 days from delivery of the tenant packet to apply for funds. Call if the packet is missing.",
      "Pregunta a Seattle por TRAO si hay demolición, obras mayores o cambio de uso. La ciudad da 30 días desde la entrega del paquete al inquilino para pedir fondos. Llama si falta.",
    ],
  },
  {
    key: "deposit",
    scope: "scopeBoth",
    title: ["Pay move-in costs over time", "Pagar los gastos de entrada en cuotas"],
    summary: [
      "Security deposit, fees or last month’s rent",
      "Depósito de garantía, cargos o último mes de alquiler",
    ],
    lead: [
      "Ask in writing to spread out the deposit, nonrefundable fees and any advance last month’s rent. Request a signed schedule with amounts and due dates. Budget separately for first month’s rent and any holding fee.",
      "Pide por escrito pagar en cuotas el depósito, los cargos no reembolsables y el último mes por adelantado. Pide un calendario firmado con montos y fechas. Calcula aparte el primer mes y cualquier cargo de reserva.",
    ],
    contacts: ["city", "referral", "backup"],
    detail: [
      [
        "Under Washington’s rule, a landlord need not offer installments if deposits and nonrefundable fees together are at most 25% of the first full month’s rent and no last month’s rent is due at the start. Holding fees have a separate rule.",
        "Según la norma estatal, no se exigen cuotas si los depósitos y cargos no reembolsables suman como máximo el 25 % del primer mes completo y no se exige el último mes al inicio. Los cargos de reserva tienen otra regla.",
      ],
      [
        "Seattle has its own protections. For Seattle agreements of six months or longer, the City describes six equal monthly payments for the security deposit, move-in fees and advance last month’s rent. Ask about shorter terms and pet deposits separately.",
        "Seattle tiene protecciones propias. Para contratos de seis meses o más en Seattle, la ciudad indica seis cuotas mensuales iguales para el depósito de garantía, cargos de entrada y último mes adelantado. Consulta aparte plazos más cortos y depósitos por mascotas.",
      ],
      [
        "Check the rules for the new rental before agreeing. Ask the Seattle helpline for a Seattle home or 211 for a local referral elsewhere. Verify the listing and who would receive the money.",
        "Verifica las reglas de la nueva vivienda antes de aceptar. Consulta a la línea municipal para una vivienda en Seattle o al 211 para recursos en otra localidad. Comprueba el anuncio y quién recibirá el dinero.",
      ],
    ],
    script: [
      "I’d like to pay eligible move-in costs in installments. Can you itemize the charges and give me the schedule in writing?",
      "Quisiera pagar en cuotas los gastos de entrada que correspondan. ¿Puede detallar los cargos y darme el calendario por escrito?",
    ],
    resources: ["charges", "city"],
    paper: [
      "Ask in writing about installments for the deposit, fees and last month’s rent. Location, amounts and lease length matter. Check exceptions and get a signed schedule before committing.",
      "Pregunta por escrito si puedes pagar en cuotas el depósito, los cargos y el último mes. Importan lugar, montos y duración del contrato. Revisa excepciones y pide un calendario firmado.",
    ],
  },
  {
    key: "listing",
    scope: "scopeUS",
    title: ["A rental ad or payment looks wrong", "Un anuncio o pago de alquiler sospechoso"],
    summary: [
      "A deposit before a tour, copied photos or pressure to wire money",
      "Depósito antes de la visita, fotos copiadas o presión para transferir dinero",
    ],
    lead: [
      "Pause before sending money or identification. Find the manager’s website yourself and call the number there. Verify the home and who can rent it out. Photos alone can come from a real listing.",
      "Antes de enviar dinero o identificación, detente. Busca por tu cuenta el sitio de la administración y llama al número que aparece allí. Verifica la vivienda y quién puede alquilarla. Las fotos pueden ser de un anuncio real.",
    ],
    contacts: [],
    detail: [
      [
        "Visit in person or ask someone you trust to see the home. Search the address for conflicting listings. Walk away from pressure to pay by wire, gift card or cryptocurrency.",
        "Visita la vivienda o pide a alguien de confianza que lo haga. Busca la dirección para comparar anuncios. No aceptes presiones para pagar por giro, tarjeta de regalo o criptomoneda.",
      ],
      [
        "Already paid? Contact your bank or payment provider right away through a number or app you know. Ask if the payment can be stopped or reversed. Keep the ad, messages and receipts. Recovery is uncertain.",
        "¿Ya pagaste? Contacta enseguida a tu banco o servicio de pago por un número o una aplicación que conozcas. Pregunta si se puede detener o revertir el pago. Guarda el anuncio, los mensajes y recibos. Recuperar el dinero no es seguro.",
      ],
    ],
    script: [
      "I found an ad for this property. Is the unit for rent? Can you verify the agent and who is authorized to take a deposit?",
      "Vi un anuncio de esta vivienda. ¿Está en alquiler? ¿Puede confirmar la identidad del agente y quién tiene autorización para recibir el depósito?",
    ],
    resources: ["listing", "recovery"],
    paper: [
      "Visit the rental and call the manager at a number you find independently before sending money or ID. Already paid? Contact the bank or payment provider immediately and ask about reversal.",
      "Visita la vivienda y llama a la administración con un número que busques por tu cuenta antes de enviar dinero o identificación. Si pagaste, pide ya al banco o servicio de pago que intente revertirlo.",
    ],
  },
];
