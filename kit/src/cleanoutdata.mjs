// Public household information only. See docs/architecture/king-county-cleanout.md
// for the checks needed before extending this guide's schedule.
export const checked = "2026-12-28";
export const reviewBy = "2027-03-28";

const program = "https://kingcounty.gov/en/dept/dnrp/waste-services/hazardous-waste-program";
const product = `${program}/household/products`;
export const sources = {
  locations: `${program}/household/disposal-facilities`,
  products: product,
  mobile: "https://kingcounty.gov/wastemobile",
  station:
    "https://kingcounty.gov/en/dept/dnrp/waste-services/garbage-recycling-compost/solid-waste-facilities/algona",
  spill: "https://alert.seattle.gov/hazmat/",
  fire: "https://seattle.gov/fire/safety-and-community/lithium-ion-battery-safety",
  warningSigns:
    "https://seattle.gov/documents/Departments/Fire/Business/CAM1200-LithiumIonBatterySafety.pdf",
  carrier: "https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartB",
  paint: "https://www.paintcare.org/states/washington/",
  medicine: "https://doh.wa.gov/you-and-your-family/safe-medication-return",
  sharps:
    "https://kingcounty.gov/en/dept/dph/health-safety/environmental-health/healthy-water-air-soil/sharps-disposal/personal-sharps-disposal",
};
export const phones = {
  county: "206-296-4692",
  paint: "855-724-6809",
  medicine: "844-482-5322",
  sharps: "206-263-9566",
};

// Pacific local civil time. Sunday is element zero. 0 = no published hours,
// 8 = 8 am to 4 pm, 9 = 9 am to 5 pm. The garbage station may have different hours.
export const sites = [
  {
    id: "north",
    name: "North Seattle",
    address: "12550 Stone Ave N, Seattle, WA 98133",
    days: [9, 9, 9, 0, 0, 0, 0],
    seattle: true,
  },
  {
    id: "south",
    name: "South Seattle",
    address: "8100 2nd Ave S, Seattle, WA 98108",
    days: [0, 0, 0, 0, 9, 9, 9],
    seattle: true,
  },
  {
    id: "factoria",
    name: "Factoria",
    address: "13800 SE 32nd St, Bellevue, WA 98005",
    days: [9, 0, 8, 8, 8, 8, 9],
    seattle: false,
  },
  {
    id: "algona",
    name: "South County · Algona",
    address: "35101 W Valley Hwy S, Algona, WA 98001",
    days: [9, 8, 8, 0, 8, 8, 9],
    seattle: false,
  },
];

function entry(id, path, page, label, guidance) {
  return { id, path, source: page ? `${product}/${page}` : product, label, guidance };
}

// Separate a possible site visit, another service and phone-first cases.
// Choosing a category cannot determine the condition or exact contents.
export const products = [
  entry(
    "latex",
    "paint",
    "paint-latex-water-based-acrylic",
    ["Latex or water-based paint", "Pintura de látex o al agua"],
    [
      "This includes acrylic paint. County hazardous waste sites don’t take it. Ask PaintCare for a partner that takes your type and quantity. Call the site before leaving.",
      "Incluye la pintura acrílica. Los centros de residuos peligrosos del condado no la reciben. Pregunta a PaintCare qué centros aceptan ese tipo y cantidad. Llama al centro antes de ir.",
    ],
  ),
  entry(
    "oil",
    "county",
    "paint-oil-based",
    ["Oil-based paint", "Pintura al aceite"],
    [
      "Check the label for the type of paint. The county lists a 5-gallon limit per container and 50 gallons of waste total per trip. PaintCare may also take it.",
      "Comprueba el tipo de pintura en la etiqueta. El condado indica un máximo de 5 galones por envase y 50 galones de residuos en total por viaje. PaintCare también podría recibirla.",
    ],
  ),
  entry(
    "spray",
    "county",
    "spray-paint",
    ["Spray paint", "Pintura en aerosol"],
    [
      "Use the county route for cans with paint left in them. The county lists up to 5 gallons per container and 50 gallons of waste total per trip.",
      "Si queda pintura en la lata, consulta los centros del condado. El límite indicado es de 5 galones por envase y 50 galones de residuos en total por viaje.",
    ],
  ),
  entry(
    "cells",
    "county",
    "batteries",
    ["Intact household batteries", "Pilas domésticas intactas"],
    [
      "Keep batteries out of Seattle garbage. For intact lithium or rechargeable cells, protect the terminals with tape or wrap each separately. For household cells, check the 25 lb individual and 50 lb combined limits. If a lithium battery swells or is damaged, stop using it and call first.",
      "En Seattle, las pilas no van a la basura. Para pilas de litio o recargables intactas, cubre los polos con cinta o envuelve cada una por separado. Confirma los límites de 25 libras por unidad y 50 en total. Si una pila de litio se daña o se hincha, deja de usarla y llama primero.",
    ],
  ),
  entry(
    "vehicle",
    "ask",
    "batteries",
    ["Vehicle or damaged battery", "Batería de vehículo o dañada"],
    [
      "Stop using a swollen or damaged lithium battery. If there’s no immediate danger, call before moving a damaged or recalled battery. Ask about bike or scooter batteries. County sites exclude electric vehicle batteries and list up to five lead-acid car or marine batteries per visit.",
      "Deja de usar la batería de litio si está dañada o hinchada. Si no hay peligro inmediato, llama antes de mover una batería dañada o retirada del mercado. Pregunta por las de bicicleta o patinete. Los centros no reciben baterías de vehículos eléctricos. Admiten hasta cinco de plomo y ácido de auto o embarcación por visita.",
    ],
  ),
  entry(
    "gas",
    "county",
    "propane-butane-tanks",
    ["Small propane or butane tank", "Tanque pequeño de propano o butano"],
    [
      "Check the marked size before travel. County limits are 8 gallons per tank and five tanks per trip. Ask about any larger or unmarked cylinder first. Use the hazardous waste area, never the regular garbage line.",
      "Confirma la capacidad indicada antes de salir. El límite es de 8 galones por tanque y cinco tanques por viaje. Pregunta primero por cilindros más grandes o sin marca. Ve al área de residuos peligrosos. Evita la fila de basura común.",
    ],
  ),
  entry(
    "fuel",
    "county",
    "gasoline-fuel",
    ["Gasoline or liquid fuel", "Gasolina o combustible líquido"],
    [
      "Call about the approved safety can and labeling before travel. The county lists a maximum of 5 gallons per container and 25 gallons of fuel per trip.",
      "Llama antes de ir para confirmar el tipo de bidón de seguridad y el etiquetado exigidos. El condado indica un máximo de 5 galones por envase y 25 galones de combustible por viaje.",
    ],
  ),
  entry(
    "cleaner",
    "county",
    "all-purpose-cleaners",
    ["All-purpose cleaner", "Limpiador multiuso"],
    [
      "Check the label for CAUTION, WARNING, DANGER or POISON. For cleaners with these warnings, check the county limits of 5 gallons per container and 50 gallons of waste total per trip. If unsure, call.",
      "Busca CAUTION, WARNING, DANGER o POISON en la etiqueta. Si aparecen estas advertencias, consulta los límites del condado de 5 galones por envase y 50 galones de residuos en total por viaje. Si tienes dudas, llama.",
    ],
  ),
  entry(
    "pesticide",
    "county",
    "pesticides",
    ["Home or garden pesticide", "Pesticida de uso doméstico"],
    [
      "Ask about household pesticides or weed killers. Professional products are excluded. The county lists up to 5 gallons per container and 50 gallons of waste total per trip.",
      "Pregunta por pesticidas o herbicidas de uso doméstico. Se excluyen los de uso profesional. El condado indica un máximo de 5 galones por envase y 50 galones de residuos en total por viaje.",
    ],
  ),
  entry(
    "bulb",
    "county",
    "fluorescent-light-bulbs",
    ["Fluorescent bulbs and tubes", "Focos y tubos fluorescentes"],
    [
      "Check space before going. A site can fill up. The limit is 15 fluorescent tubes or lamps per vehicle per visit. High-intensity discharge lamps have a separate limit of two. Call first about broken lamps.",
      "Pregunta si hay espacio antes de salir. El límite es de 15 tubos o lámparas fluorescentes por vehículo y visita. Hay un límite aparte de dos lámparas de descarga de alta intensidad. Llama primero si están rotas.",
    ],
  ),
  entry(
    "meds",
    "medicine",
    "medicine",
    ["Unwanted medicine", "Medicamentos que ya no necesitas"],
    [
      "Use Washington’s Safe Medication Return for eligible medicines. Ask about a drop box or mail-back supplies. Keep medicines out of the garbage, drain and county hazardous waste sites.",
      "Usa el programa estatal de devolución de medicamentos para los productos aceptados. Pregunta por buzones o sobres de devolución. Evita la basura, el desagüe y los centros de residuos peligrosos del condado.",
    ],
  ),
  entry(
    "needles",
    "sharps",
    "sharps-needles-syringes",
    ["Personal needles or lancets", "Agujas o lancetas de uso personal"],
    [
      "Ask Public Health about the right sharps container and collection box. Sites differ. Keep sharps out of garbage, recycling, medicine boxes and county hazardous waste sites.",
      "Pregunta a Salud Pública por el recipiente y el punto de entrega adecuados. Cada lugar tiene sus requisitos. Evita la basura, el reciclaje, los buzones de medicamentos y los centros de residuos peligrosos.",
    ],
  ),
  entry(
    "unclear",
    "ask",
    "",
    ["Other, damaged or unknown", "Otro, dañado o sin identificar"],
    [
      "Call the county before handling or transporting it. Describe what you already know. Ask where it belongs and how to proceed safely. This includes paint of an unknown type or an unmarked tank.",
      "Llama al condado antes de tocarlo o llevarlo. Explica lo que ya sabes. Pregunta a dónde debe ir y cómo proceder de forma segura. Incluye pintura de tipo desconocido o un tanque sin marca.",
    ],
  ),
];

export const words = {
  open: ["Paint, batteries and more", "Pintura, pilas y más"],
  tool: ["Before you pack", "Antes de empacar"],
  place: ["Seattle & King County", "Seattle y el condado de King"],
  title: ["Where can I take it?", "¿Dónde lo llevo?"],
  summary: [
    "Find local drop-offs and other options for paint, batteries and more.",
    "Busca centros de entrega y otras opciones para pintura, pilas y más.",
  ],
  close: ["Close", "Cerrar"],
  lang: ["Español", "English"],
  reset: ["Clear choices", "Borrar selección"],
  emergency: [
    "Fire, hazardous spill, a popping or hissing lithium battery, or other immediate danger?",
    "¿Incendio, derrame peligroso, batería de litio que hace chasquidos o silba, u otro peligro inmediato?",
  ],
  urgent: [
    "Leave the area, warn others to stay away and call 911 from safety.",
    "Sal del lugar, avisa a los demás que se alejen y llama al 911 desde un lugar seguro.",
  ],
  help: ["King County Haz Waste Help Line", "Línea del condado para residuos peligrosos"],
  hours: [
    "Mon–Sat, 9 am–5 pm, except holidays. Ask for an interpreter.",
    "De lunes a sábado de 9 a. m. a 5 p. m., salvo festivos. Puedes pedir un intérprete.",
  ],
  household: [
    "For households in King County, including Seattle. For a business or another county, check with your own waste service.",
    "Para hogares del condado de King, incluido Seattle. Para un negocio o fuera del condado, consulta al servicio de residuos que te corresponde.",
  ],
  prompt: ["What’s left?", "¿Qué te queda?"],
  pick: [
    "Choose all that apply. Keep damaged, unknown or unmarked items out of the trip until you call.",
    "Elige todas las opciones que correspondan. Llama antes de llevar algo dañado, desconocido o sin etiqueta.",
  ],
  selected: ["Selected", "Selección"],
  review: ["See my options", "Ver mis opciones"],
  choose: ["Change choices", "Cambiar selección"],
  group: ["Your options", "Tus opciones"],
  county: ["Check county sites", "Consulta los centros del condado"],
  ask: ["Call before moving this", "Llama antes de mover esto"],
  other: ["Other return services", "Otros programas de devolución"],
  paint: ["PaintCare Washington", "PaintCare en Washington"],
  medicine: ["Washington Safe Medication Return", "Devolución de medicamentos en Washington"],
  sharps: ["Public Health · Seattle office", "Salud Pública · Oficina de Seattle"],
  rule: ["County guidance", "Guía del condado"],
  check: ["Check before you go", "Confirma antes de salir"],
  station: ["Algona station details", "Datos del centro de Algona"],
  products: ["Find another product", "Buscar otro producto"],
  mobile: ["Traveling Wastemobile", "Servicio móvil Wastemobile"],
  locations: [
    "Current sites, hours and home collection",
    "Centros, horarios y recolección a domicilio",
  ],
  queue: [
    "Look for the hazardous waste entrance. Regular garbage hours and lines are different.",
    "Busca la entrada de residuos peligrosos. La basura común tiene otra fila y otros horarios.",
  ],
  alt: [
    "The drop-off hours below apply only to products in this section. Check the other items separately.",
    "Los horarios del condado solo se aplican a los productos de esta sección. Consulta las demás opciones por separado.",
  ],
  locationsIntro: [
    "The county lists no fee or appointment for eligible household drop-offs. Check the site, product, limits and transport instructions first. A mixed load can have lower limits.",
    "Para residuos domésticos aceptados, el condado indica que no se paga ni se pide cita. Confirma el centro, el producto, los límites y cómo transportarlo. Si llevas varios productos puede haber límites menores.",
  ],
  correction: [
    "The former Auburn Wastemobile has closed. Some older listings still show it. For South County, confirm the Algona entrance by phone.",
    "El antiguo Wastemobile de Auburn cerró. Algunas listas aún lo incluyen. Para South County, confirma por teléfono la entrada en Algona.",
  ],
  home: ["Can’t get to a site?", "¿No puedes ir a un centro?"],
  access: [
    "If you live in King County, are 65 or older or have a disability and can’t reach a site, call the help line about free home collection by appointment. Allow one to two weeks. Keep hazardous waste off the curb.",
    "Si resides en el condado de King, tienes 65 años o más o una discapacidad y no puedes acudir a un centro, llama para solicitar recolección gratuita en casa con cita. Puede tardar una o dos semanas. No dejes residuos peligrosos en la acera.",
  ],
  excludes: [
    "Home collection excludes latex paint, tires, electronics and medicine. Ask about other limits.",
    "La recolección en casa excluye pintura de látex, llantas, aparatos electrónicos y medicamentos. Pregunta por otros límites.",
  ],
  script: [
    "I’m moving. Can I describe the product, amount and condition? What service can take it, how do I get it there safely, and when should I come?",
    "Voy a mudarme. ¿Puedo describir el producto, la cantidad y su estado? ¿Qué servicio lo recibe, cómo lo llevo de forma segura y cuándo puedo ir?",
  ],
  say: ["What to ask", "Qué preguntar"],
  interpreter: ["In Spanish", "En inglés"],
  instructions: [
    "For an interstate move, tell the mover about potential hazards before packing. A disposal listing gives no permission to ship anything.",
    "Si te mudas a otro estado, avisa a la empresa sobre posibles peligros antes de empacar. Que un centro reciba algo no significa que puedas enviarlo en la mudanza.",
  ],
  when: ["Pick a day to check", "Consulta la fecha de tu visita"],
  date: ["Seattle date", "Fecha en Seattle"],
  earlier: ["Previous day", "Día anterior"],
  later: ["Next day", "Día siguiente"],
  today: ["Today in Seattle", "Hoy en Seattle"],
  timing: [
    "Usual hazardous waste hours in Seattle time. Confirm closures and capacity before leaving. This schedule has no live updates.",
    "Horario habitual de residuos peligrosos en la hora de Seattle. Confirma cierres y capacidad antes de salir. El horario no se actualiza en tiempo real.",
  ],
  normal8: ["8 am–4 pm", "8 a. m.–4 p. m."],
  normal9: ["9 am–5 pm", "9 a. m.–5 p. m."],
  closed: ["No scheduled hours", "Sin horario ese día"],
  holiday: ["Holiday closure", "Cerrado por festivo"],
  next: ["Next scheduled day", "Próximo día previsto"],
  wait: ["Check another date with the county.", "Consulta otra fecha con el condado."],
  past: [
    "Choose today or a later date. Confirm dates directly with the county.",
    "Elige hoy o una fecha posterior. Confirma las fechas con el condado.",
  ],
  expired: [
    "These hours need a fresh check. Call the county or open its current directory before planning a trip.",
    "Hace falta verificar estos horarios. Llama al condado o abre el directorio actualizado antes de planear el viaje.",
  ],
  invalid: [
    "Choose a real calendar date or use the county directory.",
    "Elige una fecha válida o consulta el directorio del condado.",
  ],
  range: ["Dates covered", "Fechas incluidas"],
  checked: ["Information checked", "Información verificada"],
  warningSigns: [
    "Seattle Fire · Battery warning signs (PDF)",
    "Bomberos de Seattle · Señales de peligro en las baterías (PDF)",
  ],
  fire: ["Seattle Fire · Lithium batteries", "Bomberos de Seattle · Baterías de litio"],
  spill: ["AlertSeattle · Hazardous spills", "AlertSeattle · Derrames peligrosos"],
  carrier: ["FMCSA · Interstate moving", "FMCSA · Mudanzas entre estados"],
  references: ["Sources and limits", "Fuentes y límites"],
  notes: [
    "Independent guide for households. Choices stay in this view. Official links need internet access and may open in English.",
    "Guía independiente para hogares. Las opciones solo se mantienen en esta vista. Los enlaces oficiales requieren internet y pueden abrirse en inglés.",
  ],
  clear: ["Start over", "Empezar de nuevo"],
  preview: ["Print…", "Imprimir…"],
  beforePrint: ["Before printing", "Antes de imprimir"],
  share: ["Share this text", "Compartir este texto"],
  sharePreview: ["Review a copy", "Revisar una copia"],
  sharePrivacy: [
    "The text below includes your choices and any date shown. Check it before sharing. Anyone who receives it can keep a copy.",
    "El texto incluye tus opciones y la fecha indicada. Revísalo antes de compartirlo. Quien lo reciba puede guardar una copia.",
  ],
  print: ["Print my options", "Imprimir mis opciones"],
  site: ["Household hazardous waste sites", "Centros de residuos domésticos peligrosos"],
  privacy: [
    "Printing includes your choices and any date shown. Turn off browser headers and footers to leave out the file path. Keep your copy private.",
    "La impresión incluye tus opciones y la fecha indicada. Desactiva los encabezados y pies de página del navegador para ocultar la ruta del archivo. Guarda tu copia en un lugar privado.",
  ],
  selectOne: [
    "Choose a product first. If you aren’t sure, choose Other.",
    "Primero elige un producto. Si no estás seguro, elige Otro.",
  ],
  newTab: ["opens in another tab", "se abre en otra pestaña"],
  fallback: [
    "This copy can show the contact list, but the interactive check is unavailable. Call before a trip.",
    "Esta copia muestra los contactos, pero la consulta interactiva no está disponible. Llama antes de salir.",
  ],
};
