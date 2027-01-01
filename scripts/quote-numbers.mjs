// Common lexical grammar for JavaScript RegExp and Foundation NSRegularExpression.
// Both readers match against lower-case text with horizontal spacing folded. Keep all
// decimal separators, signs and parentheses until the whole token has been accounted for.
import { readFileSync, writeFileSync } from "node:fs";

const r = String.raw;
const whole = r`(?:[0-9]{1,3}(?:,[0-9]{3}){1,2}|[0-9]{1,7})`;
const sign = r`(?:([+\-−]) ?)?`;
const currency = r`(?:(usd ?\$?|us ?\$|\$) ?)?`;
// Groups 1...7 are the opening parenthesis, outer sign, currency, inner sign,
// magnitude, trailing currency, closing parenthesis. The reader checks pairing.
const money = r`(?:(\() ?)?${sign}${currency}${sign}(${whole}(?:\.[0-9]{1,2})?)(?: ?(usd)\b)?(?: ?(\)))?`;
const quantity = r`${whole}(?:\.[0-9]{1,3})?`;
const pound = r`(?:lbs?\.?|pounds?)`;
const cubic = r`(?:cu\.? ?ft\.?|ft[³3]|ft\^3|cubic (?:feet|foot))`;
const unit = r`(?:${pound}|${cubic})`;
const leader = r`(?: ?(?::|=|\.{2,}) ?| )`;
const total = r`(?:(?:(?:grand|estimated|estimate|binding|final|quoted|move|moving|not[ -]to[ -]exceed) )?total(?: (?:cost|charges?|price|amount|estimate|due|for (?:the )?move|based on this weight|\((?:non[ -]?)?binding\)))?|(?:binding|moving|move|price) estimate|(?:quoted|estimated|move|moving) (?:cost|price|charges?)|not[ -]to[ -]exceed(?: price| amount)?)`;
const deposit = r`(?:(?:booking |required |reservation )?deposit(?: (?:of|amount|required(?: to book)?|due(?: at (?:signing|booking))?))?|(?:down payment|booking deposit))`;
const tail = r`(?: ?\((?:(?:non[ -]?)?binding|includes full value protection|based on an estimated ${quantity} ${pound})\))?\.?`;
const receipt = r`^(?:${total}${leader}@${tail}|(?:we can do your move for |price )?@ total(?:, [a-z0-9 ]{1,48} included)?\.?)$`;
const weight = r`(?:(?:(?:estimated|shipment|total|net|approximate) )?weight|est\.? wt\.?)`;
const volume = r`(?:(?:(?:estimated|shipment|total|approximate) )?volume|est\.? vol\.?)`;
function shipment(label, units) {
  return r`^(?:(?:${label}${leader})?@ ?${units}(?: estimated)?|${label} \(${units}\)${leader}@)\.?$`;
}
// A service label can contain a limit, a conditional payment or a
// second price written out in words. Keep these for human review in
// all three readers. Never infer a negative sign from a past refund.
const conditionalService = r`(?:^|[^\p{L}])(?:up[ -]to(?! [0-9]{1,3} (?:days?|nights?|weeks?|months?)(?!\p{L}))|at (?:most|least)|starting (?:at|from)|capped(?: at)?|cap of|no more than|as (?:much|low|high|little) as|subject to|estimated|approximately|around|roughly|provisional|ceiling|range|may (?:be|apply)|refunded|reimbursed|credited|applied|included|free|gratis|waive[ds]?|already|dollars?|cents?|upwards of|potential|possible|contingent|variable|conditional|on request|upon request|if needed|not to exceed|por confirmar|sujet[ao]s? a|a partir de|hasta(?! [0-9]{1,3} (?:d[ií]as?|noches?|semanas?|mes(?:es)?)(?!\p{L}))|como (?:m[aá]ximo|m[ií]nimo)|m[aá]ximo|m[ií]nimo|aproximad(?:[ao]s?|amente)|estimad[ao]s?|incluid[ao]s?|devuelt[ao]s?|acreditad[ao]s?|reembolsad[ao]s?|deducid[ao]s?|opcional(?:es)?|d[oó]lar(?:es)?|centavos?|pendientes?|anulad[ao]s?|gratuit[oa]s?|sin (?:cargo|costo)|s[oó]lo si|podr[ií]a|dependiendo de|de ser necesario|exent[ao]s?)(?!\p{L})`;
// A complete, single USD hourly rate is its own line. A detached
// modifier may belong to the amount beside it, including across pages.
// Keep both neighbors for human review when the attachment is unclear.
const hourlyUSD = r`(?:usd ?\$?|\$|us ?\$) ?[0-9]{1,5}(?:\.[0-9]{1,2})?`;
const hourlyUnit = r`(?:/ ?(?:hr|h|hour)|per hour|por hora)`;
const hourlyService = r`(?:rate|tarifa|labor|crew|moving labor|packing|loading|unloading|truck rental|mano de obra|equipo|trabajo|embalaje|carga|descarga)`;
const perUnit = r`(?:per (?:additional )?(?:person|worker|crew|box|trip|day|unit|piece|truck|load|lb|pound|mile|hour|hr)|por (?:cada )?(?:persona|trabajador|equipo|hora|milla|libra|kilo|caja|unidad|pieza|viaje|carga|cami[oó]n|d[ií]a|pie c[uú]bico))(?!\p{L})`;
const qualification = r`(?:optional|waive[ds]?|refunded|credited|already paid|not included|excluded|provisional|not final|may apply|if (?:needed|required|requested|applicable|used)|only if needed|opcional|reembolsad[ao]s?|acreditad[ao]s?|ya pagad[oa]s?|no incluid[ao]s?|excluid[ao]s?|incluid[ao] sin cargo|si (?:se (?:necesita|solicita|requiere|usa)|corresponde|aplica)|sujet[ao] a cambios)`;
const qualifier = r`^(?:[*•(\[] ?)?(?:${perUnit}|(?:${qualification})(?: ?[).:;\]]{0,2})$|(?:s[oó]lo si|solamente si|siempre que|hasta|a partir de|starting (?:at|from)|as (?:low|high) as|subject to)(?!\p{L}))`;
const rules = {
  conditionalService,
  rowOutside: r`(?:^|[^\p{L}])(?:sub[ -]?total|paid|payments?|amount due|balance|deductible|valuation|already credited|declared value|coverage|restante|saldo|pagado|abonado|pagos?|pendiente|deducible|cobertura|valor declarado)(?!\p{L})`,
  rowRates: r`(?:[/×%]|(?:^|[^\p{L}])(?:hourly|[0-9] ?x|per|each|rate|hours?|hrs?|pounds?|cu[ .]?ft|lbs?|miles?|volumen|peso|por (?:cada |persona|trabajador|hora|milla|unidad|caja|pieza|libra)|cada|horas?|tarifa|libras?|millas?|pies c[uú]bicos|unidades?)(?!\p{L}))`,
  rowServices: r`(?:^|[^\p{L}])(?:transport(?:ation|e)?|moving|move|move fee|line[ -]?haul|labor|pack(?:ers?|ing)?|unpacking|wrapping|cartons?|boxes|packing materials|materials|supplies|padding|storage|loading|unloading|loading crew|shuttle|warehouse|carrying|long carry|access fee|parking|permits?|tolls?|fuel|surcharge|stairs?|stair carry|elevator|hoisting|handling|disassembly|assembly|service|fees?|tax(?:es)?|crating|piano|truck|rental|travel|driving|weighing|pickup|delivery|mudanza|flete|trabajo|mano de obra|embalaje|desembalaje|empaques?|desempaque|empaquetado|desmontaje|montaje|servicios?|combustible|materiales|cajas?|estacionamiento|almacenamiento|escaleras|ascensor|peajes?|permisos?|impuestos?|alquiler|camión|traslado|entrega|recogida|carga|descarga|manejo|acarreo|recargos?|cargos?)(?!\p{L})`,
  rowUnsafeLabel: r`(?:^|[^\p{L}])(?:code|pin|keypad|lock|key|password|clave|port[oó]n|c[oó]digo|contrase[nñ]a|account|credit card|bank|card|tarjeta|cuenta|iban|ssn|address|apartment|tel[eé]fono|domicilio|direcci[oó]n|apartamento|calle|avenida|acceso|https?|sms|mailto|email|otp|passcode|cvv|routing|document id|usdot|usd|www)(?!\p{L})|[0-9]{4}`,
  rowUncertain: r`(?:^|[^\p{L}])(?:aprox|o|rango|entre|si|solo si|no|excluido|opcional|por confirmar|según|mínimo|máximo|ejemplo|anulado|anterior|estimad[ao]s?|desde|hasta)(?!\p{L})`,
  spaces: r`[ \t\u00a0\u2007\u202f]+`,
  unsafe: r`[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Cs}\u034f\ufffd]`,
  // An explicit foreign denomination anywhere on this estimate makes a bare dollar
  // ambiguous. An identifier such as USDOT never supplies a currency.
  foreign: r`(?:(?!\$)\p{Sc}|(?:^|[^a-z])(?:cad|cdn|aud|nzd|ils|nis|bzd|crc|afn|bhd|kwd|pkr|bdt|idr|thb|twd|kes|ars|dop|vef|dkk|nok|vnd|aed|tnd|bgn|czk|huf|cnh|uah|xof|xpf|bds|mxn|eur|gbp|jpy|hkd|inr|cny|rmb|chf|brl|sgd|sek|php|pln|krw|rub|zar|yen|euros?|pesos?|rupees?|canadian dollars?|australian dollars?|can\.? dollars?|(?:cop|pen|canadian|australian) ?\$|pounds? sterling|sterling)\b|(?:^|[^a-z])(?:ca?|au?|nz|hk|mx|s) ?\$)`,
  money,
  exact: r`^${money}$`,
  amountBefore: r`(?:[+−–—~($%/\-]|[0-9][,.]?|[a-z0-9#_.,]$) ?$`,
  amountAfter: r`^(?:[0-9]|[.,] ?[.,0-9]|[a-z_]| ?[+\-−–—%$)/]| ?(?:per\b|each\b|plus\b|for each\b|(?:a|an) (?:day|hour|mile|pound)\b|(?:\(|via )?(?:credits?|refund|cr|discount)\b|hours?\b|hrs?\b|miles?\b|minutes?\b|workers?\b|movers?\b|items?\b|pieces?\b|boxes\b|feet\b|kg\b|km\b|units?\b|${unit}(?![a-z])|or \S|to ?[$0-9]))`,
  moneyContext: r`(?:^| )(?:usdot|mc|miles?|weight|volume|shipment size|registration|number|quantity|pounds?|date|page|rate|per (?:hour|mile|pound)) ?[:#=]? ?$`,
  adjustment: r`\b(?:credits?|cr|minus|discount|refund|less|deduct(?:ion)?|rebate|coupon|savings)\b`,
  quantity,
  measured: r`^(${quantity})(?: ?(${unit}))?$`,
  pounds: r`^${pound}$`,
  feet: r`^${cubic}$`,
  numberBefore: r`(?:[a-z0-9_.#,]|[-+−$%/(] ?|[0-9][.,]? |usd ?|[.][ ]?)$`,
  numberAfter: r`^(?:[0-9]|[.,] ?[.,0-9]|(?!${unit}\b)[a-z_]| ?(?:[+\-−%$/)]|usd\b|[0-9]))`,
  weight: shipment(weight, pound),
  volume: shipment(volume, cubic),
  total: receipt,
  deposit: r`^(?:a )?${deposit}${leader}@(?:,? (?:due )?(?:at (?:booking|signing)|to (?:book|reserve)))?\.?$`,
  // Additional rows that could carry competing terms. A single clearly stated
  // amount repeated on another page is harmless. An unresolved alternative isn't.
  maybeTotal: r`(?:^(?:(?:revised|original|option [ab12]|previous|new|old|corrected|alternate|updated|proposed) ?[:\-]? )?${total}\b(?! (?:deposit|weight|volume|miles?|time|hours?|units?|pieces|items?|boxes)\b)|\btotal(?: price| charge| cost)? ?[:=]? ?(?:[$0-9]|usd\b)|\b(?:estimate|option [a-z0-9]) ?[:=] ?(?:\$|usd\b|[0-9])|[0-9] total\b)`,
  maybeDeposit: r`^(?:(?:a|revised|original|previous|new|old|corrected|alternate|updated) ?[:\-]? )?${deposit}\b`,
  maybeWeight: r`^${weight}\b|^${quantity} ?${pound}\b`,
  maybeVolume: r`^${volume}\b|^${quantity} ?${cubic}\b`,
  // A detached heading can be the other half of a second price. Do not
  // associate it with an adjacent amount, or silently ignore it.
  detached: r`^(?:(?:revised|original|option [ab]|previous|new|old|corrected|alternate|updated|proposed) ?[:\-]? )?(?:.{0,30}\btotal(?: (?:cost|charges?|price|amount|estimate|due|for (?:the )?move))?|${deposit}|${weight}|${volume}|not[ -]to[ -]exceed(?: price| amount)?)(?: ?[:=.\-]+)?(?: ?(?:usd|\$|n/a|none|tbd|pending|waived|zero|cancelled|\?))?$`,
  detachedValue: r`^(?:(?:usd|us)? ?\$|[+\-−(]? ?\$? ?[0-9]|usd\b|n/a\b|none\b|zero\b|waived\b|unknown\b|tbd\b)`,
  priceCredit: r`(?:^|[^\p{L}])(?:cr[eé]ditos?|descuento|reembolso|ajuste a favor|devoluci[oó]n|rebaja|menos|bonificaci[oó]n|deducci[oó]n|cup[oó]n|ahorro)(?!\p{L})`,
  priceHold: r`(?:^|[^\p{L}])(?:balance|paid|payments?|down[ -]?payment|advance payment|sub[ -]?total|saldo|pagado|abonado|pagos?|pendiente|deducible|cobertura|valor declarado|restante|retenido|precio|cotizaci[oó]n|desconocido|reservado|requerido|por hora|por libra|tarifa|opcional|horas?|condicional|por persona|si|cada|anulad[ao]|cancelad[ao]|equipo no incluido|ejemplo|disponible|unit price|quoted|example|if|hourly|estimated price|discounted)(?!\p{L})`,
  priceStreet: r`^(?:street address|address|origin|destination) ?: ?[0-9]{1,6} (?:[a-z]{1,30} ){1,5}(?:ave(?:nue)?|st(?:reet)?|way|road|rd|place|blvd|boulevard|lane|ln)\.?$`,
  priceWeight: r`^peso(?: (?:total|estimado|del env[ií]o|de la mudanza|neto))? ?[:=]? ?[0-9]{1,7}(?:[,.][0-9]{1,3}){0,3} ?(?:kg|kilogramos?|lb[s]?|libras?)\.?$`,
  pricePolicy: r`(?:^|[^\p{L}])(?:(?:will not|cannot|won['’]?t|does not|doesn['’]?t) change|(?:can|may) go down,? (?:but )?(?:never|not) up|not (?:by )?(?:weight|volume|cubic (?:ft|feet)|mileage))(?!\p{L})`,
  priceQuantity: r`^[0-9]{1,7}(?:[.,][0-9]{1,3}){0,3} ?(?:cubic (?:feet|foot)|cu\.? ?ft\.?|ft[³3]|lb[s]?|pounds?|kilogramos?|kg|libras?|pies c[uú]bicos|boxes|pieces|workers|hours|items|movers|miles)(?!\p{L})`,
  // A competing price might appear outside a recognized “Label: value”.
  // Compatibility spelling may withhold a field but cannot populate one.
  priceControls: r`[\p{Cf}\p{Cc}\p{Zl}\p{Zp}\u034f\ufffd]`,
  priceSignal: r`(?:\p{Sc}|(?:^|[^a-z])usd\b|[0-9][.,][0-9]{2}\b)`,
  priceHeading: r`(?:^|[^\p{L}])(?:totales?|total|importe|monto|price|estimate|quote|bid|precio|presupuesto|estimado|cotizaci[oó]n|(?:current|revised|updated|new|old|final|corrected|replacement|changed|adjusted|previous|original|agreed|alternative|proposed|alternate|full|second) (?:amount|cost|offer|bill|charges?)|cost[eo] final|(?:amount|cost|charges?) (?:of|for) (?:the |your )?move|move (?:will (?:cost|be)|costs?)|(?:mudanza|traslado) (?:costar[aá]|cuesta))(?!\p{L})`,
  depositHeading: r`(?:^|[^\p{L}])(?:deposits?|down[ -]?payment|(?:money|[0-9]) down|pre[ -]?payment|advance payment|anticipos?|dep[oó]sitos?|pago (?:inicial|por adelantado)|adelanto|se[nñ]a|se[nñ]al)(?!\p{L})`,
  otherTotal: r`(?:^|[^\p{L}])(?:(?:quote|estimate|bid) ?# ?(?:[a-z]{1,8}[- ]?)?[0-9]{1,14}(?:[- ][a-z]{1,4})?(?! ?[$%])|[0-9]{1,3}(?:%| percent) of (?:(?:the|this|your|our) )?(?:estimate|quote|total)(?! ?[:=$0-9])|(?:signing|accepting|receipt of) (?:this|the|our) (?:estimate|quote)|deductible[,.]? (?:(?:is |already )?included in (?:the|this) )?(?:total|estimate|quote) (?:above|on|shown|listed)|sub[ -]?total|(?:estimate|quote|price|bid) (?:type|number|id|date|expires|valid until|reference|per|each)|(?:peso|volumen|tiempo|distancia|duraci[oó]n|kilometraje) (?:total|estimad[ao])|total (?:deposit|down payment|weight|volume|size|time|(?:crew |labor )?hours?|miles?|minutes?|duration|mileage|distance|cubic feet|pounds?|inventory|(?:number of |packing )?(?:workers?|movers?|items?|boxes|pieces|units?)|paid|payments?|tax|de (?:cajas|piezas|horas|art[ií]culos|millas|pagos)|pagado|del dep[oó]sito))(?!\p{L})`,
  priceArticle: r`(?:^| )(?:cambi[oó]|ascendi[oó]|baj[oó]|subi[oó]|aument[oó]|pasa|pas[oó]|equivale|llega|ajusta|requests?|requested|requesting|needs?|require[sd]?|wants?|include[sd]?|charges?|pay(?:ing)?|is|has) a (?=\$)`,
  priceSpelled: r`(?:^|[^\p{L}])(?:hundred|thousand|million|cientos|mil|mill[oó]n|d[oó]lares|dollars)(?!\p{L})`,
  pricePending: r`(?:^|[^\p{L}])(?:no|sin|none|not(?![ -]to[ -]exceed)|never|n/a|tbd|tbc|pending|waive[ds]?|void(?:ed)?|withdrawn|incorrect|doesn['’]t|don['’]t|isn['’]t|changes?|changed|removed|zero|expired|cancel[l]?ed|stale|to be (?:determined|confirmed|decided)|unconfirmed|superseded|replaced|retracted|ignore|disregard|invalid|negotiable|example|sample|confidential|pendiente|exent[ao]|anulad[ao]|anulamos|eliminad[ao]|dispensad[ao]|cancelad[ao]|por confirmar|no vigente|cambi[oó]|sustituido|gratis|cero)(?!\p{L})`,
  // Only an independent party heading can excuse a trailing unit.
  priceParty: r`^(?:company|provider|vendor|mover|moving company|carrier|transporting carrier|rental company|empresa) ?:[^$@0-9?]{1,160}$`,
  priceMetadata: r`^(?:company|provider|vendor|mover|moving company|carrier|transporting carrier|rental company|service|estimate type|type of estimate|price type|quote type|pricing type|empresa) ?:[^$@0-9?]{1,160}$`,
  priceLine: r`^(?:(?:hourly rate|rate per hour|tarifa por hora) ?[:=] ?${hourlyUSD}(?: ?${hourlyUnit})?|${hourlyService}${leader}${hourlyUSD} ?${hourlyUnit})\.?$`,
  priceNumber: r`\p{Nd}`,
  priceDate: r`^(?!.*(?:\p{Sc}|%|\busd\b))(?:(?:your |a |confirmed |booking |required )?deposit(?:s| policy)? (?:is |becomes? |will be )?(?:non[ -]?)?refundable (?:until |on |after |at )?|dep[oó]sito (?:no )?reembolsable (?:hasta el |el )?)(?:(?:[0-9]{1,4}[/.-]){2}[0-9]{1,4}|[a-záéíóú]+ [0-9]{1,2},? [0-9]{4}|[0-9]{1,2} de [a-z]+ de [0-9]{4})[.]?$`,
  priceBare: r`^(?:anticipo|dep[oó]sito|pago inicial|precio(?: total)?|presupuesto|costo total|estimate|quote|price|(?:[a-z]+ )?total(?: estimado| \(revised\))?) ?[:=]?[?!.]?$`,
  priceVersion: r`(?:^|[^\p{L}])(?:revision|replaces?|previous|revised|corrected|additional|alternate|original|prior|old|new|expired|updated|superseded|revisi[oó]n|sustituye|anterior|revisad[ao]|corregid[ao]|nuev[oa])(?!\p{L})`,
  priceRecognition: r`^(?:(?:grand|estimated|agreed|contract|estimate) total|(?:estimated )?total (?:estimated charges|estimate|estimated cost|cost|price|for the move|charges|quoted)|total|quoted total|final price|price for move|(?:rental|reservation|booking|grand|estimated) total(?: charges?)?|total estimado|total de la mudanza|precio total|importe total|costo total|total cotizado|total del presupuesto|total de cargos|total de servicios|monto total)${leader}@\.?$`,
  depositRecognition: r`^(?:(?:required|booking|reservation) deposit|deposit(?: amount| required| due| requested)?|down payment|dep[oó]sito(?: inicial| requerido| para reservar)?|anticipo|pago inicial)${leader}@\.?$`,
  serviceBreaks: r`[^\p{L}\p{M}\p{N}]+`,
  line: r`^(.+?)${leader}@\.?$`,
  holdLabel: r`(?:${conditionalService}|[$@%+−=×#]|[,.][0-9]|[-/(]$|\b(?:amount|payments?|hours?|net|no|remaining|except|sub[ -]?total|total|quote|deposit|balance|due|down payment|estimate|minimum|maximum|discounted|amount paid|already paid|paid|option(?:al)?|not|excluded?|excludes|excluding|waived?|cancelled|cancel(l)?ation|deductible|declared|valuation|expired|replaced|previous|tbd|hourly|per|rate|times|each|additional if|from [0-9]|up to \$|[0-9] ?x)\b)`,
  question: r`(?:\?|[<>{}\[\]@]|\b(?:or|unless|if|alternatively|approx(?:imately)?|ignore|instead|example|sample|up to the|from \$|price range|no longer|doesn.t|void|revised to)\b)`,
  prior: r`(?:${qualifier}|(?:^| )(?:${perUnit}|up to|a partir de|hasta) ?[:.]?$|(?:[$+−–—(=/-]|[0-9],|(?:^| )(?:minus|credit|less|refund|discount|per|or|not|from|subtotal|balance|cancelled|old|exclude[d]?|optional|sample|example|void|alternate|option [1-9ab]|estimated range|hourly|(?:usd )?per (?:lb|mile|hour)|no longer valid|not applicable|not final|has changed|[0-9]+ ?x) ?[:.]?)$)`,
  following: r`(?:${qualifier}|^(?:[.%$)/+−–—-]|[0-9]{1,2} ?%|(?:or|per|plus|minus|to|through|instead|hourly|each|(?:rate )?only if|usd per|not included|except|excluding|is incorrect|is waived|replaced by|has been replaced|after required|up to|no longer valid|not (?:the|applicable|final)|has changed|is cancel[l]?ed|void|${unit}|kg|hours?|miles?)(?:[ :.]|$)))`,
};
const note = "// Generated by node scripts/quote-numbers.mjs. Do not edit.";
const entries = Object.entries(rules);
const ts = [
  note,
  ...entries.map(([name, value]) => {
    const row = `export const ${name} = ${JSON.stringify(value)};`;
    return row.length > 100 ? row.replace(" = ", " =\n  ") : row;
  }),
  "",
].join("\n");
const swift = [
  note,
  "import Foundation",
  "",
  "enum QuoteNumberPatterns {",
  ...entries.map(([name, value]) => {
    if (value.includes('"#') || value.includes("\\#") || value.includes("\n"))
      throw Error("Plain rules only");
    return `    static let ${name} = try! NSRegularExpression(pattern: #"${value}"#)`;
  }),
  "}",
  "",
].join("\n");
for (const [path, data] of [
  ["packages/ai/src/quote-number-patterns.ts", ts],
  ["kit/src/pricerules.mjs", ts],
  ["ios/Packages/HomerDomain/Sources/HomerDomain/QuoteNumberPatterns.swift", swift],
]) {
  const file = new URL(`../${path}`, import.meta.url);
  if (process.argv.includes("--check")) {
    if (readFileSync(file, "utf8") !== data)
      throw Error(`Regenerate ${path} with node scripts/quote-numbers.mjs`);
  } else writeFileSync(file, data);
}
