// Public prompts only. The resident keeps their paperwork and contacts the
// office directly. These examples never contain their times, names or address.
export const words = {
  entry: ["Make a pickup plan", "Preparar un plan de recogida"],
  paperHelp: [
    "If anything may have left, confirm who has it and where it is before arranging another pickup. Check access, elevator and curb time separately. Keep all replies and receipts.",
    "Si es posible que se hayan llevado algo, confirme quién lo tiene y dónde está antes de acordar otra recogida. Revise por separado el acceso y los horarios del ascensor y de la zona de carga. Guarde las respuestas y los recibos.",
  ],
  short: ["Late pickup", "Retraso en la recogida"],
  back: ["Back", "Atrás"],
  restart: ["Start over", "Volver a empezar"],
  toHelp: ["Back to pickup help", "Volver a la ayuda de recogida"],
  toIssue: ["More help", "Más ayuda"],
  privacy: [
    "Nothing is booked, changed or sent here. Closing this plan clears your answers.",
    "Aquí no se reserva, cambia ni envía nada. Al cerrar el plan se borran sus respuestas.",
  ],
  custody: ["Did anyone take any of your things?", "¿Alguien se llevó algo suyo?"],
  custodyHint: [
    "Count an earlier trip, a separate crew or even one box. Check with anyone who was there.",
    "Cuente también un viaje anterior, otro equipo o incluso una sola caja. Consulte a quien haya estado allí.",
  ],
  keepCare: ["No, we have everything", "No, lo tenemos todo"],
  tookSome: ["Yes, at least one thing", "Sí, al menos una cosa"],
  unclear: ["I’m not sure", "No lo sé"],
  findItems: ["Locate those things first", "Primero averigüe dónde están sus cosas"],
  trace: [
    "Compare the inventory, receipts and photos with what’s still there. Call the carrier’s office at a number you verified. Confirm who has each item before arranging another pickup.",
    "Compare el inventario, recibos y fotos con lo que queda. Llame al transportista a un número verificado. Confirme quién tiene cada cosa antes de acordar otra recogida.",
  ],
  findAsk: [
    "Which items were collected, by whom and when? Where are they now? Please send the handoff record, what’s still due for pickup and the next contact in writing.",
    "¿Qué recogieron, quién lo recogió y cuándo? ¿Dónde está ahora? Por favor, envíen por escrito un comprobante de la entrega, qué falta por recoger y a quién contactar.",
  ],
  checkFirst: ["Check before anyone else loads", "Verifique antes de que alguien más cargue"],
  traceUnknown: [
    "Check with the people at the pickup and the carrier. Look for a signed inventory or a receipt. Keep what’s left with you while you check.",
    "Consulte a quienes estuvieron allí y al transportista. Busque un inventario firmado o un recibo. Mantenga el resto bajo su cuidado mientras averigua.",
  ],
  checkAsk: [
    "Has anyone collected anything under this booking? Please confirm the items, location and person responsible in writing, or confirm nothing has left yet.",
    "¿Se ha retirado algo con esta reserva? Confirmen por escrito los artículos, su ubicación y quién está a cargo, o que todavía no se ha retirado nada.",
  ],
  office: ["What did the office say?", "¿Qué dijo la oficina?"],
  officeHint: [
    "Use a number you found independently. Check both the broker and the company doing the move. A text from a new number isn’t confirmation.",
    "Use un número que haya buscado por su cuenta. Consulte al intermediario y a la empresa que hará la mudanza. Un mensaje de otro número no es una confirmación.",
  ],
  waiting: ["I don’t have an answer", "No tengo respuesta"],
  newWindow: ["They gave a later time", "Dieron una hora más tarde"],
  canceled: ["They say it’s canceled", "Dicen que se canceló"],
  substitute: ["They offered a different crew", "Ofrecieron otro equipo"],
  checkStatus: ["Ask if the booking is active", "Pregunte si sigue la reserva"],
  waitNote: [
    "Check the agreed dates and time window in your paperwork. Keep trying the office through a verified channel. Silence alone doesn’t cancel your booking.",
    "Revise las fechas y el horario acordados en sus documentos. Siga intentando contactar a la oficina por un medio verificado. La falta de respuesta no cancela por sí sola la reserva.",
  ],
  waitAsk: [
    "Is this booking still active? Please confirm the carrier, crew and pickup window in writing. I’m asking for an update only.",
    "¿Sigue vigente esta reserva? Confirmen por escrito el transportista, el equipo y el horario de recogida. Solo pido información.",
  ],
  confirmTime: ["Get the new window in writing", "Pida el nuevo horario por escrito"],
  laterNote: [
    "Compare the new window with the one you agreed to. Check both buildings before agreeing to a change. Ask how a delay affects charges, delivery and storage.",
    "Compare el nuevo horario con el acordado. Consulte a ambos edificios antes de aceptar un cambio. Pregunte cómo afecta el retraso al precio, la entrega y el almacenamiento.",
  ],
  laterAsk: [
    "Please send the delay notice and revised pickup and delivery windows. When could loading start? What would change in the price? I haven’t agreed to a change.",
    "Envíenme el aviso de retraso y los nuevos horarios de recogida y entrega. ¿Cuándo podrían empezar a cargar? ¿Cambiaría el precio? Aún no acepto cambios.",
  ],
  getStatus: ["Confirm what was canceled", "Confirme qué se canceló"],
  cancelNote: [
    "Check the written terms before making another booking. Verify who took the deposit. A cancellation message alone doesn’t establish a refund or fee.",
    "Revise las condiciones por escrito antes de otra reserva. Verifique quién cobró el anticipo. Un aviso de cancelación por sí solo no determina si hay reembolso o cargo.",
  ],
  cancelAsk: [
    "Who canceled, when and under which terms? Please confirm the booking status, any fee, what happens to my deposit and the dates in writing. I’m not requesting cancellation.",
    "¿Quién canceló, cuándo y bajo qué condiciones? Confirmen por escrito el estado de la reserva, cualquier cargo, qué pasa con mi anticipo y las fechas. No solicito cancelar.",
  ],
  verifyCrew: ["Check the new crew and payee", "Verifique quién viene y quién cobra"],
  crewNote: [
    "Pause before paying again or handing anything over. Verify the actual carrier, its authority and who will take your things. A second deposit can’t verify a replacement.",
    "Antes de pagar otra vez o entregar sus cosas, verifique el transportista, sus permisos y quién se hará cargo. Un segundo anticipo no sirve para verificar al reemplazo.",
  ],
  crewAsk: [
    "Who is sending this crew? Please confirm the carrier, truck, price, payee and deposit credit in writing. What happens to the first booking? I’m not authorizing a change.",
    "¿Quién envía a este equipo? Confirmen por escrito el transportista, camión, precio, beneficiario y anticipo acreditado. ¿Qué pasa con la reserva inicial? No autorizo cambios.",
  ],
  access: ["Check building access", "Consulte el acceso al edificio"],
  accessAsk: [
    "When must we clear the loading space and return keys? Is there another safe slot for the elevator and loading area? Please confirm any cost or change in writing.",
    "¿Cuándo debemos despejar la zona de carga y devolver las llaves? ¿Hay otro horario seguro para el ascensor y la zona de carga? Confirmen cualquier costo o cambio por escrito.",
  ],
  curb: [
    "Check the street signs and permits separately. In Seattle, ask about extending the reserved time and whether a replacement truck has the right permit.",
    "Revise los letreros y permisos de la calle por separado. En Seattle, pregunte si se puede ampliar la reserva y si el camión de reemplazo tiene el permiso necesario.",
  ],
  keep: [
    "Keep the original agreement, all time windows, contact attempts and replies. Save payment records and receipts for extra costs. Reimbursement isn’t certain.",
    "Guarde el acuerdo original, los horarios, los intentos de contacto y las respuestas. Conserve comprobantes de pago y recibos de gastos extra. No hay garantía de reembolso.",
  ],
  deposit: [
    "Ask how any deposit will be credited or returned and when. Get an answer in writing before committing again. Keep your belongings supervised.",
    "Pregunte cómo y cuándo se aplicará o devolverá el anticipo. Pida respuesta por escrito antes de comprometerse de nuevo. Mantenga sus pertenencias bajo vigilancia.",
  ],
  route: [
    "Check the whole trip and the agreement. Ask about delay rules for an interstate household shipment. For a move within Washington, check with the UTC. Other services can have different terms.",
    "Revise el viaje completo y el acuerdo. Si la mudanza es entre estados, consulte las reglas sobre retrasos. Si es dentro de Washington, pregunte a la UTC. Otros servicios pueden tener otras condiciones.",
  ],
  sources: ["Official guidance online", "Guías oficiales en línea"],
  washingtonSite: ["Washington UTC · Check a mover", "UTC de Washington · Verificar una empresa"],
  federalSite: ["FMCSA · Interstate delays", "FMCSA · Retrasos entre estados"],
  seattleSite: [
    "Seattle · Temporary no parking zones",
    "Seattle · Zonas temporales de no estacionar",
  ],
  timing: ["Check the time left", "Calcular el tiempo disponible"],
  timingHint: [
    "Optional. Compare the wait and loading time with the access you still have.",
    "Es opcional. Compare la espera y la carga con el tiempo que le queda de acceso.",
  ],
  minutes: ["Count from now", "Cuente desde ahora"],
  minutesHint: [
    "Enter whole minutes from now, up to 1,440. Use the first cutoff that matters. Allow time to clear the space safely.",
    "Use minutos enteros, hasta 1440. Cuente desde ahora hasta el primer límite de acceso. Incluya tiempo para despejar la zona con seguridad.",
  ],
  left: ["Access left in minutes", "Minutos de acceso que le quedan"],
  leftHint: ["Use 0 if access has ended.", "Ponga 0 si se terminó el acceso."],
  wait: ["Minutes until loading can start", "Minutos hasta poder empezar a cargar"],
  waitHint: [
    "Use 0 if ready now. Leave blank if unknown.",
    "Ponga 0 si ya pueden empezar. Si no sabe, déjelo en blanco.",
  ],
  need: ["Minutes to load and clear", "Minutos para cargar y despejar"],
  needHint: [
    "Include setup and cleanup. Leave blank if unknown.",
    "Incluya la preparación y la limpieza. Si no sabe, déjelo en blanco.",
  ],
  compute: ["Check these times", "Calcular con estos tiempos"],
  privateTime: [
    "These minutes clear when you leave this step or switch away from the guide. Nothing runs in the background.",
    "Los minutos se borran al salir de este paso o cambiar de aplicación. No hay un reloj en marcha.",
  ],
  invalid: ["Check the minutes", "Revise los minutos"],
  next: ["Next", "Siguiente"],
  done: ["Done", "Listo"],
  badLeft: [
    "Enter access left as 0 to 1440 whole minutes.",
    "Indique los minutos de acceso con un número entero de 0 a 1440.",
  ],
  badWait: [
    "For the wait, enter 0 to 1440 whole minutes or leave it blank.",
    "Para la espera, escriba un número entero de 0 a 1440 o deje el campo en blanco.",
  ],
  badNeed: [
    "For loading, enter 1 to 1440 whole minutes or leave it blank.",
    "Para cargar, escriba un número entero de 1 a 1440 o deje el campo en blanco.",
  ],
  missingPair: [
    "Add the wait, the loading time or both.",
    "Indique la espera, el tiempo de carga o ambos.",
  ],
  expired: ["No access time left", "Ya no queda tiempo de acceso"],
  noRoom: ["No loading time at that start", "A esa hora no quedaría tiempo para cargar"],
  latest: ["They’d need to start within {n}", "Tendrían que empezar en {n} como máximo"],
  now: ["They’d have to start now", "Tendrían que empezar ahora"],
  tooLong: ["Even starting now, {n} short", "Incluso si empiezan ahora, falta tiempo · {n}"],
  available: ["Time to load and clear · {n}", "Tiempo para cargar y despejar · {n}"],
  margin: ["Time to spare · {n}", "Tiempo de margen · {n}"],
  exact: ["Exactly enough, with no margin", "El tiempo justo, sin margen"],
  shortBy: ["Short by {n}", "Falta tiempo · {n}"],
  leftLabel: ["Access left", "Acceso restante"],
  startLabel: ["Wait to start", "Espera para empezar"],
  loadLabel: ["Loading and clearing", "Carga y salida"],
  afterWait: ["Time after the wait", "Tiempo tras la espera"],
  minute: ["1 minute", "1 minuto"],
  many: ["{n} minutes", "{n} minutos"],
  avoidRush: [
    "Ask for another safe arrangement before starting. Don’t rush or assume you can stay longer.",
    "Antes de empezar, pida otra opción segura. No se apure ni dé por hecho que puede quedarse más tiempo.",
  ],
  askStart: [
    "Ask when the crew can actually start. Any later would leave too little time.",
    "Pregunte cuándo puede empezar el equipo. Si empieza más tarde, no alcanzará el tiempo.",
  ],
  askNeed: [
    "Ask how long the work will take. There’s no loading estimate yet.",
    "Pregunte cuánto durará el trabajo. Aún falta calcular el tiempo de carga.",
  ],
  verifyBoth: [
    "Confirm the start, the time needed and the cutoff before relying on this. Leave room for delays.",
    "Confirme la hora de inicio, la duración y el límite de acceso. Deje margen para retrasos.",
  ],
  estimate: [
    "Based only on the minutes you entered. Recheck if time passes. This isn’t a timer, booking, access approval or bill.",
    "Solo se usaron los minutos que indicó. Vuelva a calcular si pasa tiempo. No es un reloj, reserva, permiso de acceso ni factura.",
  ],
};

export const links = {
  washingtonSite: "https://www.utc.wa.gov/hiring-mover",
  federalSite: "https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartF",
  seattleSite: "https://www.seattle.gov/transportation/permits-and-services/permits/tnp",
};

export const language = (lang) => (key) => words[key][lang === "es" ? 1 : 0];
