// Vocabulary for finding possible schedule corrections, never for
// generating a date. Rules see folded words only and do not keep excerpts.
// Regenerate the native vocabulary with node kit/make-schedulecheck.mjs.
export const phrases = {
  pickup:
    "pick ?up|p i c k u p|loading|load day|load date|recogida|recoleccion|carga|recoger|recogemos",
  delivery:
    "deliver(?:y|ed|ies)?|d e l i v e r y|drop ?off|unloading|unload day|unload date|entreg(?:a|ar|amos)|descarga",
  start:
    "service (?:day|date|window|start)|job (?:date|window)|empty container|start (?:day|date|window)|rental start|inicio|fecha de servicio",
  end: "return|collection|drop ?off|end (?:day|date|window)|rental end|devolucion|devolver|retorno|regreso",
  deadline:
    "cancel (?:by|on|before|no later|until)|cancell?ation (?:date|cut ?off|deadline|period|window)|deadline to cancel|deadline (?:removed|extended|moved|changed)|(?:no longer|not) refundable (?:after|from)|fecha limite de cancelacion|plazo (?:para cancelar|de cancelacion)|cancelar (?:antes|hasta)",
  day: "[0-9]{4} [0-9]{1,2} [0-9]{1,2}|[0-9]{1,2} [0-9]{1,2} [0-9]{2,4}|[0-9]{1,2}(?:st|nd|rd|th)|(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?) [0-9]{1,2}|[0-9]{1,2} (?:de )?(?:ene(?:ro)?|feb(?:rero)?|mar(?:zo)?|abr(?:il)?|may(?:o)?|jun(?:io)?|jul(?:io)?|ago(?:sto)?|sep(?:tiembre)?|oct(?:ubre)?|nov(?:iembre)?|dic(?:iembre)?)|[0-9]{8}",
  weekday:
    "sun(?:day)?|mon(?:day)?|tue(?:s(?:day)?)?|wed(?:nesday)?|thu(?:r(?:s(?:day)?)?)?|fri(?:day)?|sat(?:urday)?|lunes|martes|miercoles|jueves|viernes|sabado|domingo",
  relative:
    "today|tomorrow|hoy|manana|pasado manana|(?:next|this|coming|following|previous|last) (?:day|month|week|weekend)|(?:esta|otra|proxima) semana|semana (?:proxima|que viene|siguiente)|dia siguiente|[0-9]+ days? (?:early|later|earlier)|a day (?:later|earlier)",
  update:
    "suspend(?:ed)?|suspension|suspendid[oa]|reschedul(?:e|ing|ed)|postpon(?:e|ed|ement)|delay(?:ed)?|push(?:ed)?|shift(?:ed)?|moved?|mov(?:es|ing) to|instead|later|earlier|advanced|chang(?:e|ed|ing|es)|replac(?:e|es|ed)|cancel(?:l?ed|l?ing)?|new|updat(?:e|ed)|revis(?:e|ed|ion)|amended|extension|correction|corrected|old|prior|original|outdated|reprogram\\w*|aplaz\\w*|adelant\\w*|cancelad\\w*|cancela|cancelacion|pospuest\\w*|cambi\\w*|nuev[oa]s?|actualiz\\w*|retras\\w*|se mueve|ya no|anula\\w*|corregi\\w*|anteriores?",
  uncertain:
    "do not (?:use|rely|accept|schedule|book)|don t (?:use|book)|tentative(?:ly)?|not (?:yet )?(?:final|confirmed|certain|available|correct|valid|guaranteed|set)|no longer|subject to (?:change|confirmation|availability)|pending|uncertain|maybe|unconfirmed|to be (?:confirmed|decided|determined|set|arranged)|tbd|tbc|tba|unknown|flexible|still (?:checking|open)|withdrawn|provisional|put on hold|put off|on hold|en pausa|won t happen|will not happen|no se hara|wrong|mistake|error|invalid|incorrect|void|ignore|disregard|scratch|called off|is off|are off|day off|sin fecha|pendientes?|por (?:confirmar|definir|decidir)|a confirmar|tentativ[oa]s?|no (?:use|utilice|confirmad[oa]s?|podemos confirmar)|sujet[oa]s? a cambio|sin confirmar|incorrect[oa]s?|descart\\w*|ignor\\w*",
  negative:
    "no (?:pickup|pick up|delivery|loading|drop off|cancel[l]?ation deadline)|cannot (?:confirm|pick|deliver|move you)|can t move you|can t (?:confirm|pick|deliver)|do not (?:deliver|pick|load)|not until|no (?:hay )?(?:recogida|entrega)",
  schedule:
    "dates|days|schedule|itinerary|timetable|both stops|appointments?|rescheduling|move (?:is off|called off|cancell?ed|postponed)|move date|can t move you|cannot move you|truck reservation|booking|reservation|fechas|horario|mudanza|reserva|ambos dias",
  superseded:
    "do not use (?:this|these|the (?:earlier|previous|prior))|ignore (?:this|that|the last|previous|the previous)|disregard (?:this|that|the last|previous|the previous)|(?:new|revised) (?:schedule|dates) (?:to follow|below)|(?:supersedes|replaces) (?:all|the prior|the original|previous|earlier)|do not use$|descarte (?:este|lo anterior)|ignore (?:lo anterior|esto)",
  lead: "or|o|instead|through|until|to|alternatively|actually|maybe|correction|but|except|not|no|only|also|between|later|not before|sorry|scratch|wrong|ignore|disregard|changed to|new date|revised date|updated date|change to|delayed until|next week|prior week|en lugar de|sino|solo|hasta|cambio de fecha|nueva fecha|fecha actualizada|fecha pendiente|correccion|no antes",
  exclusive:
    "^(?:or|instead|tentative(?: only)?|uncertain|pending|cancelled|canceled|not final|not confirmed|no longer valid|to be confirmed|subject to change|maybe|tbd|tbc|unknown|sorry wrong date|wrong (?:week|date|day)|ignore that|scratch that|the proposal is withdrawn|por confirmar|pendiente|sin confirmar|cancelad[oa]|incorrect[oa])$",
  dateTopic: "date|day|week|date window|fecha|dia|semana",
  unaffected:
    "(?:does not|doesn t|will not|won t) (?:change|affect)|(?:dates|date|pickup|delivery) (?:is |are |remain )?(?:unchanged|confirmed|as scheduled)|^(?:there (?:is|are) )?no changes? to (?:the )?(?:pickup|delivery|return|schedule)(?: date)?$|^(?:la )?fecha de (?:recogida|entrega) no cambia$|sin cambios|(?:recogida|entrega|fechas) confirmad[ao]s?",
  other:
    "invoice|issue date|issued|estimate (?:date|expires|valid)|payment|paid|balance|deposit|refund(?:able)?|telephone|phone|parking permit|credit card|credit|receipt|quote|fee|fees|charges?|toll|tax|tips?|surcharge|rate|insurance|coverage|access code|gate code|password|pack|packing|call|address|code|city|cities|stairs|cost|price|total|miles|mileage|factura|pago|deposito|tarifa|saldo|gastos|ciudad|codigo|llame|embalaje",
  transaction:
    "fees?|surcharge|price|rates?|charges?|invoice|estimate|payment|deposit|balance|credit|cost|total|instructions?|policy|receipt|ciudad|gastos|factura|pago|saldo|tarifa",
  independent:
    "^(?:(?:company|vendor|carrier|equipment|role|pickup city|pick up city|delivery city|return city|drop off city|service city|ciudad) |(?:invoice|issue|estimate|quote|payment|billing|deposit|receipt|survey|permit|packing) date |(?:fecha de (?:factura|pago|cotizacion)) |(?:please )?call during the day |we offer next day delivery$|parking permit |(?:pay|payment|balance|deposit) due |(?:estimate|quote) (?:is valid|expires) )",
  changedService:
    "(?:pick ?up|delivery|loading|return|drop ?off|recogida|entrega|devolucion|move|appointments?|schedule)(?: date| window)? (?:has |is |was |se |queda )?(?:moved|cancel\\w*|suspend\\w*|changed|delayed|pushed|postponed|rescheduled|pending|put (?:on hold|off)|on hold|now|no longer|anulad\\w*|aplaz\\w*|cambi\\w*|pendiente)|(?:ignore|disregard|cancel|do not use|cannot confirm|postpone|change|move|shift|reschedule|no|cancelacion de|aplazamos) (?:the |your |la )?(?:previous |original |day of |date of )?(?:pick ?up|delivery|loading|return|recogida|entrega|devolucion)(?! (?:fees?|rates?|charges?|instructions?|city|details|address))",
  notice:
    "^(?:(?:full |partial |a )?refund (?:if |when )?(?:cancell?ed|requested)|(?:you (?:can |may |must ))?cancel|(?:changes|cancell?ations) (?:must|should) be (?:requested|made|received|submitted)) (?:at least |more than )?(?:[0-9]+|one|two|three|seven) (?:hours?|days?|business days?) (?:prior to|before) (?:the |your )?(?:scheduled )?(?:pick ?up|loading|delivery|return)(?: date| window| day)?$|^(?:please |we will )?(?:call|phone|contact|check|notify|provide|confirm)(?: us| the office| the driver| the weather| your building)? (?:a|one|the|two|three|[0-9]+) (?:days?|weeks?)(?: s notice| notice)? before (?:the |your )?(?:pick ?up|loading|delivery|return)(?: to confirm| to arrange parking| to arrange access)?$|^(?:por favor )?(?:llame|llamar|confirme) (?:el|un) dia antes de (?:la )?(?:recogida|entrega)$|^cancelaciones con [0-9]+ (?:horas|dias) de anticipacion a (?:la )?(?:recogida|entrega)$",
  shortDay: "[0-9]{1,2} ?/ ?[0-9]{1,2}",
  scheduledChange:
    "^(?:rescheduling|reschedule)(?: due to| because| both|$)|(?:all |both )?appointments? (?:cancell?ed|postponed|moved)|(?:move|schedule) (?:is |was )?(?:postponed|cancell?ed|pending|off)",
};

phrases.asLead = `^(?:${phrases.lead})`;
phrases.bareDay = `^(?:${phrases.day}|${phrases.weekday}|${phrases.relative})`;
phrases.noFee = "^(?:no|without) (?:extra |additional )?(?:fee|charge)s? ";
phrases.singleService = "^(?:pick ?up|delivery|entrega|recogida)$";
phrases.orNumber = "^(?:or|o) [0-9]+$";
const rules = Object.fromEntries(
  Object.entries(phrases).map(([key, value]) => [key, new RegExp(`\\b(?:${value})\\b`)]),
);
// Fold only to recognize conflicting evidence. A normalized spelling or
// confusable character must never become a date in the review.
export const lookalikes = {
  а: "a",
  с: "c",
  е: "e",
  і: "i",
  к: "k",
  р: "p",
  у: "y",
  о: "o",
  х: "x",
  ν: "v",
  ρ: "p",
  ι: "i",
  ο: "o",
};
function clean(input) {
  const raw = input.toLowerCase().normalize("NFKD");
  let unsafe = /[\p{Cf}\p{Cs}\p{Cc}]/u.test(raw.replaceAll("\t", " "));
  const folded = raw
    .replace(/[\p{Cf}\p{M}\p{Cs}\p{Cc}]/gu, (c) => (c === "\t" ? " " : ""))
    .replace(/[^\p{ASCII}]/gu, (c) => {
      if (Object.hasOwn(lookalikes, c)) {
        unsafe = true;
        return lookalikes[c];
      }
      return c;
    });
  const words = folded.replace(/[^a-z0-9]+/g, " ").trim();
  return { words, unsafe };
}
const trip = ["pickup", "delivery"];
const fields = [...trip, "cancellationOn"];
function risk(raw) {
  if (raw.length > 4096 || (raw.length > 1024 && new TextEncoder().encode(raw).length > 4096))
    return { fields, limit: true };
  if (!raw.trim()) return null;
  const { words, unsafe } = clean(raw);
  if (!words) return null;
  const has = (key) => rules[key].test(words);
  if (!unsafe && has("notice")) return null;
  const named = [];
  if (has("pickup")) named.push("pickup");
  if (has("delivery") && !words.includes("empty container")) named.push("delivery");
  if (has("deadline")) named.push("cancellationOn");
  const day =
    has("day") || has("weekday") || has("relative") || rules.shortDay.test(raw.normalize("NFKC"));
  const changed = has("changedService") || has("scheduledChange");
  const other = has("other");
  if (has("unaffected") && !changed && !day) return null;
  if (
    !changed &&
    !has("deadline") &&
    (has("independent") || (has("transaction") && !(day && has("dateTopic") && named.length)))
  )
    return null;
  if (has("noFee") && !day) return null;
  const signal = changed || has("uncertain") || has("negative") || has("update");
  if (named.length) {
    if (
      (has("deadline") && !other) ||
      day ||
      signal ||
      unsafe ||
      has("dateTopic") ||
      has("singleService")
    )
      return { fields: named };
    return null;
  }
  if (has("start") || has("end")) return null;
  if (has("schedule") && (signal || day || has("superseded") || words.includes("estimates")))
    return { fields: trip };
  if (has("superseded")) return { fields };
  if (other) return null;
  if (
    has("exclusive") ||
    has("bareDay") ||
    (has("asLead") && (day || signal || has("dateTopic") || has("orNumber"))) ||
    (day && (signal || unsafe)) ||
    (has("dateTopic") && signal)
  )
    return { adjacent: true };
  return null;
}
export function scan(text, rows) {
  if (!rows.length) return [];
  const active = new Map(),
    byLine = new Map(),
    concerns = new Map();
  for (const row of rows) {
    if (!active.has(row.field)) active.set(row.field, row.line);
    byLine.set(row.line, row.field);
  }
  const initial = rows.slice().sort((a, b) => a.line - b.line)[0].field;
  let previous = null,
    count = 0;
  const lines = text.split(/\r\n|[\n\r\v\f\u0085\u2028\u2029]/u);
  for (const [i, line] of lines.entries()) {
    if (!line.trim()) continue;
    const marker = byLine.get(i + 1);
    if (marker) {
      previous = marker;
      continue;
    }
    const limit = ++count > 16384;
    const hit = limit ? { fields, limit: true } : risk(line);
    if (!hit) continue;
    for (const field of hit.adjacent ? [previous ?? initial] : hit.fields) {
      if (!active.has(field)) continue;
      const issue = concerns.get(field) ?? {
        field,
        anchor: active.get(field),
        line: i + 1,
        count: 0,
        limited: false,
      };
      issue.count++;
      if (hit.limit) issue.limited = true;
      concerns.set(field, issue);
    }
    if (limit) break;
  }
  return fields.flatMap((field) => (concerns.has(field) ? [concerns.get(field)] : []));
}
