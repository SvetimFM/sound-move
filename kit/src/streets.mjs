// Seattle-only checklist, maintained in English and Spanish. Never transmit
// an answer to SDOT. See docs/architecture/seattle-curb.md for the sources.
export const sites = {
  zoneGuide:
    "https://www.seattle.gov/transportation/permits-and-services/permits/parking-permits/temporary-no-parking-permits",
  rules: "https://seattle.gov/transportation/permits-and-services/permits/tnp",
  containerGuide:
    "https://www.seattle.gov/transportation/permits-and-services/permits/storage-container-and-residential-dumpster-permits",
  curbMap:
    "https://seattlegov.zendesk.com/hc/en-us/articles/360040785074-How-to-Check-Curb-Space-Availability-or-Search-for-Temporary-No-Parking-Reservations-Using-a-Map",
  support:
    "https://www.seattle.gov/transportation/permits-and-services/permits/permitting-customer-service-support",
};
export const choices = {
  city: ["unsure", "inside", "outside"],
  equipment: ["unsure", "truck", "container", "car", "trailer"],
  space: ["unsure", "unpaid", "paid", "restricted", "offStreet"],
};
export const words = {
  chooseDate: ["Choose a day", "Elegir la fecha"],
  clearDate: ["Clear", "Borrar"],
  optional: ["Add a start for the time check (optional)", "Añadir una fecha y hora (opcional)"],
  example: [
    "24-hour time. Type 0800 for 8 AM or 1630 for 4:30 PM.",
    "Usa el formato de 24 horas. Escribe 0800 para las 8 de la mañana o 1630 para las 4 y media de la tarde.",
  ],
  opens: ["opens in another tab", "se abre en otra pestaña"],
  phoneResult: ["Ask before you schedule", "Consulta antes de fijar la fecha"],
  title: ["Seattle curb check", "Espacio en la calle en Seattle"],
  launch: ["Plan Seattle parking", "Planificar dónde estacionar en Seattle"],
  intro: [
    "Check one stop at a time. Nothing is booked or saved. No address needed.",
    "Consulta cada parada por separado. No se reserva ni se guarda nada. No hace falta la dirección.",
  ],
  city: ["Inside Seattle city limits?", "¿Dentro de los límites de la ciudad de Seattle?"],
  unsure: ["Not sure", "No lo sé"],
  inside: ["Yes, in Seattle", "Sí, en Seattle"],
  outside: ["Outside Seattle", "Fuera de Seattle"],
  equipment: ["What needs space?", "¿Qué necesita espacio?"],
  truck: ["Moving truck or van", "Camión o furgoneta de mudanza"],
  container: ["Portable storage container", "Contenedor portátil de mudanza"],
  car: ["Passenger car", "Auto particular"],
  trailer: ["Trailer", "Remolque"],
  space: ["Where?", "¿Dónde?"],
  unpaid: ["Regular unpaid curb parking", "Estacionamiento normal gratuito en la calle"],
  paid: ["Paid curb parking", "Estacionamiento de pago en la calle"],
  restricted: ["Loading zone or restricted space", "Zona de carga o espacio restringido"],
  offStreet: ["Private driveway or loading dock", "Entrada o muelle de carga privado"],
  details: ["Check with the city", "Consulta a la ciudad"],
  date: ["First day you need space", "Primer día que necesitas el espacio"],
  time: ["Start in Seattle time", "Hora de inicio en Seattle"],
  usePickup: ["Use pickup", "Usar fecha de recogida"],
  useDelivery: ["Use delivery", "Usar fecha de entrega"],
  dateNote: [
    "Use the start of the zone or the container drop-off, even if the move is later. An offered day is only a suggestion.",
    "Usa el inicio de la reserva o la llegada del contenedor, aunque la mudanza sea después. La fecha sugerida es solo una referencia.",
  ],
  timing: ["Seattle time · 24-hour clock", "Hora de Seattle · formato de 24 horas"],
  localStart: ["Start", "Inicio"],
  postTarget: ["72 hours before", "72 horas antes"],
  application: ["24 hours before", "24 horas antes"],
  datesOpen: [
    "Add the day and time for a planning calculation. Ask SDOT about fees, lead times and availability now.",
    "Añade el día y la hora para calcular las fechas. Consulta ahora con el SDOT los costos, plazos y la disponibilidad.",
  ],
  clockError: [
    "Check both the day and time. Use an unambiguous Seattle time outside a skipped or repeated hour.",
    "Revisa la fecha y la hora. Evita las horas que se omiten o se repiten en Seattle al cambiar el reloj.",
  ],
  timingNote: [
    "These are planning references. Start early. City review, weekends and holidays can take longer. Check the official instructions before relying on a date.",
    "Estas fechas son orientativas. Empieza con tiempo. La revisión municipal, los fines de semana y los días festivos pueden demorar el trámite. Comprueba las instrucciones oficiales.",
  ],
  passed: [
    "That start has arrived. Confirm permission or arrange another legal place before using the space.",
    "Ya llegó la hora de inicio. Confirma el permiso o busca otro lugar autorizado antes de usar el espacio.",
  ],
  callNow: [
    "24 hours or less remain. Call SDOT now and make a backup plan. Do not assume the space is available.",
    "Quedan 24 horas o menos. Llama al SDOT cuanto antes y prepara un plan alternativo. No des por hecho que el espacio está disponible.",
  ],
  tight: [
    "The 72-hour mark is here or has passed. Check with SDOT now and arrange a backup.",
    "Ya quedan 72 horas o menos. Consulta al SDOT ahora y busca otra opción.",
  ],
  notice: [
    "SDOT calls for applying at least 24 hours before the zone starts. Processing may take longer.",
    "El SDOT indica que hay que presentar la solicitud al menos 24 horas antes del inicio de la zona. La tramitación puede tardar más.",
  ],
  signs: [
    "Plan for signs and public notices 72 hours ahead. SDOT describes a separate 24-hour enforcement minimum. Do not wait for that minimum.",
    "Prevé colocar los letreros y avisos públicos con 72 horas de anticipación. El SDOT indica un mínimo de 24 horas para poder exigir el cumplimiento. No esperes hasta ese momento.",
  ],
  boxSigns: [
    "For a reserved space, check who posts the printed notice at least 72 hours before container placement. Confirm any metered sign arrangements with SDOT.",
    "Si reservas el espacio, confirma quién colocará el aviso impreso al menos 72 horas antes de la entrega del contenedor. Consulta al SDOT por los letreros en zonas de pago.",
  ],
  boundary: [
    "Confirm which city or county controls this street. A Seattle mailing address alone is inconclusive.",
    "Confirma qué ciudad o condado administra la calle. Una dirección postal de Seattle no basta.",
  ],
  local: [
    "Check with the local parking office, the property manager and the provider. This worksheet covers Seattle only.",
    "Consulta a la oficina local de estacionamiento, a la administración del edificio y al proveedor. Esta guía solo cubre Seattle.",
  ],
  privateSite: [
    "Confirm permission, door and overhead clearance, hours and elevator access with the property manager. Check street rules separately if anything extends onto the sidewalk or road.",
    "Confirma el permiso, las medidas de la entrada, la altura libre, el horario y el ascensor con la administración. Si se ocupa la acera o la calle, consulta también las normas municipales.",
  ],
  unknownUse: [
    "Find out what will arrive. Ask the provider about vehicle plates, size, clearance and who manages permits.",
    "Averigua qué llegará. Pregunta por las placas, el tamaño, el espacio libre y quién tramita los permisos.",
  ],
  unknownSpace: [
    "Check posted signs, payment hours and the full block. Ask SDOT if this space can be reserved.",
    "Revisa los letreros, las horas de pago y toda la cuadra. Pregunta al SDOT si se puede reservar este espacio.",
  ],
  personal: [
    "Do not use a passenger car to hold a temporary no-parking zone. Look for lawful parking or private loading space.",
    "No uses un auto particular para guardar un espacio en una zona temporal de estacionamiento prohibido. Busca estacionamiento permitido o una zona privada de carga.",
  ],
  tow: [
    "A trailer in the public right-of-way must stay attached to a vehicle. Ask SDOT about the combination and confirm space for loading before arrival.",
    "El remolque debe permanecer enganchado a un vehículo en la vía pública. Consulta al SDOT por ambos y confirma el espacio para cargar antes de llegar.",
  ],
  blocked: [
    "Loading, truck-only and other restricted zones are outside the ordinary reservation process. Ask SDOT about an alternative before scheduling.",
    "Las zonas de carga, las exclusivas para camiones y otras zonas restringidas quedan fuera del trámite normal. Pregunta al SDOT por otra opción antes de fijar la fecha.",
  ],
  permitTruck: [
    "A moving truck needs a separate Restricted Area Permit (RAP) to park in a temporary no-parking zone. Confirm truck or commercial plates and who will get the permit. Observe peak-hour limits.",
    "Para estacionar el camión en una zona temporal de estacionamiento prohibido hace falta otro permiso, el de área restringida (RAP). Confirma que tenga placas de camión o comerciales y quién tramitará el permiso. Respeta las restricciones de hora punta.",
  ],
  meter: [
    "For a paid space, find the curb space IDs and nearest address for the city application. Notify adjacent properties and businesses. Check installation dates with SDOT. No city sign work on weekends or holidays.",
    "Para un espacio de pago, busca los números de identificación de los espacios y la dirección más cercana para la solicitud municipal. Avisa a vecinos y comercios colindantes. Coordina los letreros con el SDOT. La ciudad no los instala ni retira en fines de semana o días festivos.",
  ],
  freeSigns: [
    "To reserve an unpaid space, arrange no-parking easels first. Mark dates, times and a contact. With signs in place, apply online for the unpaid area and give the actual notice posting time.",
    "Para reservar un espacio gratuito, consigue primero los letreros portátiles de no estacionar. Anota fechas, horas y un contacto. Una vez colocados, solicita la zona gratuita en línea e indica la hora real de publicación del aviso.",
  ],
  printNotice: [
    "Have a printer ready. Attach the public notice to at least two signs per block. Verify placement against the city instructions.",
    "Ten una impresora lista. Fija el aviso público en al menos dos letreros por cuadra. Comprueba la colocación según las instrucciones municipales.",
  ],
  permitBox: [
    "Before a residential container arrives on public right-of-way, get the Seattle Street Use permit. Submit the location plan through the Seattle Services Portal. Confirm clearance and final approval.",
    "Antes de recibir un contenedor para uso residencial en la vía pública, obtén el permiso Street Use de Seattle. Presenta el plano de ubicación en Seattle Services Portal. Confirma las distancias y la aprobación final.",
  ],
  sitePlan: [
    "Check a legal parking space and SDOT setbacks from corners, driveways and hydrants. Notify affected owners if using the frontage of another property.",
    "Busca un espacio legal y comprueba las distancias que exige el SDOT a esquinas, entradas e hidrantes. Avisa a los propietarios afectados si usas el frente de otro inmueble.",
  ],
  paidBox: [
    "A paid curb space also needs a temporary no-parking zone. This is separate from Street Use.",
    "En un espacio de pago también hace falta una zona temporal de estacionamiento prohibido, además del permiso Street Use.",
  ],
  reserveBox: [
    "Ask SDOT about reserving the curb with a temporary no-parking zone. Street Use alone does not hold a space.",
    "Pregunta al SDOT por una reserva de zona temporal de estacionamiento prohibido. El permiso Street Use por sí solo no reserva el espacio.",
  ],
  zoneGuide: ["SDOT · reserve curb space", "SDOT · reservar un espacio"],
  rules: ["SDOT · zone conditions", "SDOT · condiciones de la zona"],
  containerGuide: [
    "SDOT · container permits and distances",
    "SDOT · permisos y distancias para contenedores",
  ],
  curbMap: [
    "City help · find curb IDs and reservations",
    "Ayuda municipal · buscar espacios y reservas",
  ],
  support: ["SDOT · current timelines and help", "SDOT · plazos y ayuda"],
  parkingPhone: ["Traffic Permits", "Permisos de tráfico"],
  streetPhone: ["Street Use", "Uso de la vía pública"],
  done: ["Done", "Cerrar"],
  close: ["Close and clear", "Cerrar y borrar"],
  view: ["Show steps", "Ver pasos"],
  revise: ["Change details", "Cambiar datos"],
  instructions: ["Before you arrange access", "Antes de organizar el acceso"],
  privacy: [
    "Official links open online without these answers. Confirm the current rules directly. This check can’t establish availability or permission.",
    "Los enlaces oficiales se abren en línea sin enviar tus respuestas. Verifica las normas vigentes. La consulta no confirma disponibilidad ni autorización.",
  ],
};
export const numbers = { parkingPhone: "206-684-5086", streetPhone: "206-684-5253" };
export const plans = {
  unsureCity: { steps: ["boundary"], links: ["support"], calls: [] },
  outside: { steps: ["local"], links: [], calls: [] },
  driveway: { steps: ["privateSite"], links: [], calls: [] },
  passenger: { steps: ["personal"], links: ["rules", "support"], calls: ["parkingPhone"] },
  trailer: { steps: ["tow"], links: ["containerGuide", "support"], calls: ["parkingPhone"] },
  ask: { steps: ["unknownUse"], links: ["support"], calls: ["parkingPhone"] },
  needSpace: { steps: ["unknownSpace"], links: ["zoneGuide", "curbMap"], calls: ["parkingPhone"] },
  needBoxSpace: {
    steps: ["permitBox", "unknownSpace"],
    links: ["containerGuide", "support"],
    calls: ["streetPhone", "parkingPhone"],
  },
  restricted: { steps: ["blocked"], links: ["zoneGuide"], calls: ["parkingPhone"] },
  restrictedBox: {
    steps: ["blocked", "permitBox"],
    links: ["containerGuide", "zoneGuide"],
    calls: ["streetPhone", "parkingPhone"],
  },
  meter: {
    steps: ["permitTruck", "meter"],
    links: ["zoneGuide", "rules", "curbMap", "support"],
    calls: ["parkingPhone"],
    clock: "zone",
  },
  ordinary: {
    steps: ["permitTruck", "freeSigns", "printNotice"],
    links: ["zoneGuide", "rules", "support"],
    calls: ["parkingPhone"],
    clock: "easels",
  },
  paidBox: {
    steps: ["permitBox", "sitePlan", "paidBox", "meter"],
    links: ["containerGuide", "zoneGuide", "rules", "curbMap", "support"],
    calls: ["streetPhone", "parkingPhone"],
    clock: "box",
  },
  unpaidBox: {
    steps: ["permitBox", "sitePlan", "reserveBox", "freeSigns", "printNotice"],
    links: ["containerGuide", "zoneGuide", "rules", "support"],
    calls: ["streetPhone", "parkingPhone"],
    clock: "box",
  },
};
export function path({ city, equipment, space }) {
  if (city !== "inside") return city === "outside" ? "outside" : "unsureCity";
  if (space === "offStreet") return "driveway";
  if (space === "restricted") return equipment === "container" ? "restrictedBox" : "restricted";
  if (equipment === "car") return "passenger";
  if (equipment === "trailer") return "trailer";
  if (equipment !== "container" && equipment !== "truck") return "ask";
  if (space === "paid") return equipment === "container" ? "paidBox" : "meter";
  if (space === "unpaid") return equipment === "container" ? "unpaidBox" : "ordinary";
  return equipment === "container" ? "needBoxSpace" : "needSpace";
}

// Use Seattle wall time, independent of the device's local zone. Find the
// real instants that round-trip to the requested minute. A spring gap gives
// none, a fall repeat gives two. Never choose a different hour by accident.
const hour = 3_600_000;
let formatter;
function seattle(instant) {
  formatter ??= new Intl.DateTimeFormat("en-GB-u-ca-gregory-nu-latn", {
    timeZone: "America/Los_Angeles",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  });
  const parts = Object.fromEntries(
    formatter.formatToParts(new Date(instant)).map((e) => [e.type, e.value]),
  );
  return `${parts.year}-${parts.month}-${parts.day} ${parts.hour}:${parts.minute}`;
}
function utc(s) {
  return Date.parse(`${s.replace(" ", "T")}:00Z`);
}
function resolve(day, time) {
  if (
    !/^(?:19|20|21)[0-9]{2}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12][0-9]|3[01])$/.test(day) ||
    !/^(?:[01][0-9]|2[0-3]):[0-5][0-9]$/.test(time)
  )
    return null;
  const wall = `${day} ${time}`;
  const assumed = utc(wall);
  if (!Number.isFinite(assumed)) return null;
  const offsets = new Set(
    [-36, 0, 36].map((h) => {
      const check = assumed + h * hour;
      return utc(seattle(check)) - check;
    }),
  );
  const instants = [...offsets]
    .map((offset) => assumed - offset)
    .filter((d) => Number.isFinite(d) && seattle(d) === wall);
  return instants.length === 1 ? instants[0] : null;
}
export function timing(clock, day, time, now = Date.now()) {
  if (!["zone", "easels", "box"].includes(clock)) return null;
  if (!day && !time) return { status: "datesOpen" };
  if (!Number.isFinite(now) || !day || !time) return { status: "clockError" };
  try {
    const start = resolve(day, time);
    if (start === null) return { status: "clockError" };
    const hours = (start - now) / hour;
    const signs = clock !== "zone";
    return {
      status:
        hours <= 0 ? "passed" : hours <= 24 ? "callNow" : signs && hours <= 72 ? "tight" : null,
      localStart: seattle(start),
      postTarget: signs ? seattle(start - 72 * hour) : null,
      application: seattle(start - 24 * hour),
    };
  } catch {
    return { status: "clockError" };
  }
}

// All-day reminders use the earlier of three calendar days before and the
// day containing T-72h for a start at midnight. Never push a fall task later.
export function noticeOffset(day) {
  if (!day) return -3;
  const start = timing("easels", day, "00:00");
  if (!start?.postTarget) return -4;
  const nominal = new Date(utc(`${day} 00:00`) - 72 * hour).toISOString().slice(0, 10);
  return start.postTarget.slice(0, 10) < nominal ? -4 : -3;
}
