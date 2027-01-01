// Fixed public labels and vocabulary. No move or search history.
// "pairs" are phrases, "terms" can stand alone, and "near" can support a clue.
// A group requires a term on each side, in either order.
export const words = {
  launch: ["Find help", "Buscar ayuda"],
  title: ["What do you need?", "¿Qué necesitas?"],
  field: ["Search moving topics", "Buscar temas de mudanza"],
  hint: [
    "Try “missed pickup”, “charges” or “correo”. Leave out personal details.",
    "Prueba «no llegó el camión», «cargos» o «mail». Omite datos personales.",
  ],
  privacy: [
    "Searches only these tools. Your words clear when you leave.",
    "Solo se busca en estas herramientas. Al salir se borra lo que escribas.",
  ],
  clear: ["Clear", "Borrar"],
  exit: ["Close", "Cerrar"],
  browse: ["Browse all topics", "Ver todos los temas"],
  tools: ["How Homer works", "Cómo funciona Homer"],
  onlyEnglish: ["Opens in English", "Se abre en inglés"],
  uses: ["Can use this move", "Puede usar esta mudanza"],
  demo: ["Can use the example", "Puede usar el ejemplo"],
  closed: ["Can use the closed move", "Puede usar la mudanza cerrada"],
  separate: ["Separate check", "Revisión aparte"],
  noMatch: ["No matching topic", "No hay coincidencias"],
  shorter: [
    "Try one or two words, like “parking” or “charges”.",
    "Prueba con una o dos palabras, como «estacionar» o «cargos».",
  ],
  limit: ["Use up to 160 characters.", "Usa hasta 160 caracteres."],
  one: ["One matching topic", "Un tema relacionado"],
  many: ["Matching topics", "Temas relacionados"],
  whatHappened: ["Moving day and delivery", "El traslado y la entrega"],
  before: ["Movers and prices", "Empresas y precios"],
  atHome: ["The old or new home", "La vivienda anterior o la nueva"],
  prepare: ["Packing and transport", "Cajas y transporte"],
  topics: ["All topics", "Todos los temas"],
  language: ["Español", "English"],
  now: ["Urgent help", "Ayuda urgente"],
  pickup: ["A late or missed pickup", "Retraso o falta de recogida"],
  sent: ["A payment, charge or shared code", "Un pago, cargo o código compartido"],
  crew: ["An unfamiliar crew or truck", "Personal o camión desconocido"],
  held: ["Trouble getting your things back", "Problemas para recuperar tus cosas"],
  pressure: ["Pressure to pay or give a code", "Presión para pagar o dar un código"],
  higher: ["A higher price than expected", "Un precio más alto de lo esperado"],
};

// Each pair needs a clue from each side. Word order may differ.
// A renter driving a hired van has different questions from a family
// whose movers just turned up in one.
const arriving = [
  [
    "arrived in a rental|came in a rental|arrived with a rental|brought a rental",
    "movers|mover|driver|crew|moving company",
    "apartment|house|my rental|i rented|we rented|my own|i came|we came",
  ],
  [
    "rental truck|rental van|rented truck|rented van|unmarked truck|unmarked van|u haul|uhaul|truck with no name|van with no name|van without a logo|truck without a logo|rented moving truck|hired van|hired truck",
    "they arrived|crew arrived|driver arrived|arrived instead|arrived in|arrived with|showed up|turned up|pulled up|came in|came with|drove up|brought|sent|movers arrived|mover arrived",
    "my own|our own|my rental|our rental|i rented|we rented|i brought|we brought|i arrived|we arrived|my friend|a friend|i just|we just|i booked|we booked|we came|i came|i sent|we sent|they sent me|im driving|we drove|i drove",
  ],
  [
    "camion alquilado|camion rentado|camioneta alquilada|camioneta rentada|camion de alquiler|camioneta de alquiler|furgoneta de alquiler|camion de renta|camion sin nombre|camioneta sin nombre|sin rotulos|camion sin logotipo|camioneta sin logotipo|furgoneta alquilada|camioneta de renta|u haul|uhaul",
    "llegaron|vinieron|aparecieron|ha llegado|se presentaron|vienen|llego|vino|trajo|trajeron|mandaron|enviaron|acaba de llegar|acaban de llegar|aparecio",
    "mi camion|mi camioneta|mi furgoneta|mi propio|nuestra|nuestro|yo alquile|yo rente|alquilamos|rentamos|yo llevo|yo llego|mis amigos",
  ],
];

const loadChange = [
  [
    "more stuff|more belongings|more things|more boxes|more furniture|more items|bigger load|load is bigger|larger shipment|more to move|too many boxes|too much stuff",
    "than quoted|than estimated|than they|than the estimate|than expected|says|say|said|thinks|claims|claimed|claim|told me|telling me",
  ],
  [
    "mas cosas|mas cajas|mas muebles|mas bultos|mas pertenencias|carga es mas grande|carga es mayor|mas de lo previsto",
    "dice|dicen|dijeron|aseguran|afirma|afirman|cotizaron|estimaron|presupuestaron|segun ellos",
  ],
];
const unsigned =
  "blank signature|sign in blank|sign a blank|sign something blank|sign an empty form|blank paperwork|papeles en blanco|firmar algo en blanco|formulario en blanco|firmar en blanco|firma en blanco|firme en blanco|firmemos en blanco";

// Avoid treating an amount in isolation as a demand. Rental deposits
// and ordinary cost checks have their own routes.
const otherBills =
  "landlord|rent|apartment|lease|tenant|leasing|home rental|rental house|security deposit|city light|electric|power company|utility|utilities|water bill";
const otherBillsES =
  "casero|casera|alquiler|renta|arrendador|apartamento|inquilino|propietario|vivienda|compania de luz|luz|factura de gas|agua";
const advances =
  "large deposit|big deposit|huge deposit|hefty deposit|large advance|big advance|big down payment|large down payment|half up front|half upfront|payment upfront|payment up front";
const advancesES =
  "anticipo grande|gran anticipo|deposito enorme|deposito grande|anticipo enorme|deposito muy grande|anticipo muy grande|deposito muy alto|mucho de anticipo|mitad por adelantado|pago por adelantado";
const advance = [
  [
    `${advances}|deposit today|deposit right now`,
    "asked|asks|ask|asking|demands|demanding|they need|demanded|demand|want|wants|insist|require|requires|before pickup|before the move|before loading|movers|moving company",
    otherBills +
      "|i paid|i already paid|i have already paid|we already paid|i wired|i sent|we sent|we paid",
  ],
  [
    `${advancesES}|anticipo hoy|mucho dinero por adelantado`,
    "exige|exigen|pide|piden|solicitan|quiere|quieren|antes de cargar|antes de la mudanza|mudancero|transportista|empresa de mudanzas",
    `${otherBillsES}|pague|pagamos|mande|enviamos|envie|transferi|les di`,
  ],
];
const prepaid = [
  [
    advances,
    "i paid|already paid|we paid|i wired|i sent|we sent|we wired|ive paid|weve paid|i transferred|i gave them|we gave them",
    `${otherBills}|add up|deducted`,
  ],
  [advancesES, "pague|pagamos|mande|enviamos|envie|transferi|les di", `${otherBillsES}|sumar`],
];

const office = [
  ["office|company|business|movers", "has no address|no fixed address|no street address"],
  ["no|never|havent|without|wont send", "quotation in writing|written quotation|written price"],
  [
    "they|movers|company|office",
    "wont say who|wont tell me who|dont know who|cant tell who|wont identify|not their|didnt write",
  ],
  [
    "someone else|someone",
    "using the real|using the movers|using their name|using the same registration",
    "my card|my code|password",
  ],
  [
    "written quote|written estimate|written price|in writing",
    "wont|will not|refuse|refuses|refused|never got|havent received|havent gotten|didnt get",
  ],
  ["cant tell|wont say|wont tell me|dont know", "who will|who takes|who picks|who actually"],
  ["por escrito|presupuesto escrito|cotizacion escrita|precio escrito", "no|sin|nada|nunca|niegan"],
  [
    "no|sin|no se|no quieren",
    "quien me va a mudar|quien me va a llevar|quien se lleva|quien va a llevar|quien hara la mudanza",
  ],
  ["usan|usando|usaron|usa", "el nombre|el registro|el numero", "tarjeta|cuenta|codigo|banco"],
  [
    "address|office|physical location",
    "website|web site|their site|webpage|company page",
    "forward mail|post office|usps|change my address|change address|change our address|new address|dmv",
  ],
  [
    "direccion|oficina|domicilio",
    "sitio web|pagina|su web|la web|pagina web",
    "usps|correo|cambio de direccion",
  ],
  [
    "copied|stolen|cloned|impersonating",
    "number|registration|dot|usdot|license|company|name|identity",
    "plate|card|account|pin|code|password|bank",
  ],
  [
    "copiaron|suplantan|suplantaron|clonaron",
    "numero|registro|licencia|nombre|empresa|identidad",
    "placa|tarjeta|cuenta|codigo|contrasena|banco",
  ],
  [
    "office|company",
    "doesnt exist|does not exist|cant find|no such|closed down|disputed|denied|didnt write|never issued|not their|not our|isnt theirs|dont know who",
    "post office|leasing office|utility company",
  ],
  [
    "oficina|empresa",
    "no existe|donde esta|no encuentro|no tienen|nego|niega|desconoce|no es suyo|no emitio|no reconoce|no hizo el presupuesto",
    "correos|oficina de alquiler",
  ],
];
const termsInWriting = [
  "sight unseen|without seeing my|without seeing anything|without seeing our|without looking at|havent looked at|no one looked at|nobody came to look|no one came to look|didnt look at|without a survey|no survey",
  "verbal estimate|verbal quote|verbal prices|verbal price|phone quote|phone estimate|didnt see my things|no written estimate|no written quote|wont put it in writing|wont put that in writing|refuse a written|refused a written|quote is over the phone|quote over the phone|estimate over the phone|rights booklet|brochure about my rights",
  "no office|no business address|no local address|no physical address|no company name|give a company name|wont say who|who will actually|who will really|who is going to move|website seems fake|fake website",
  "sin ver mis|sin ver los|sin mirar mis|sin mirar los|no revisaron mis|no vieron mis|sin revisar mis|sin revisar los",
  "no tengo presupuesto por escrito|sin presupuesto escrito|presupuesto verbal|presupuesto de palabra|precio de palabra|cotizacion verbal|solo por telefono|nada por escrito|ponerlo por escrito|guia de mis derechos",
  "no dicen su nombre|no dan su nombre|no tienen oficina|no hay oficina|sin oficina|sin direccion fisica|quien se lleva|quien va a llevar|quien se encargara del traslado|sitio parece falso|pagina falsa",
].join("|");

export const topics = [
  {
    key: "urgent",
    paired: [...arriving, ...loadChange, ...advance, ...prepaid],
    group: "whatHappened",
    en: [
      "Goods held or price changed?",
      "Find what to say about a missed pickup, unfamiliar crew, payment request or withheld delivery.",
    ],
    es: [
      "¿Retienen tus cosas o cambió el precio?",
      "Consulta qué decir si no llegan, cambia el equipo, te piden dinero o retienen tus cosas.",
    ],
    scope: "phone",
    terms:
      "hostage hold held withheld ransom extort extortion disappear disappeared stolen thief threat threatened demanded unload unloading delivery delivered dropoff doorstep refusal refused pressure coercion scam scammed fraud cash venmo zelle bitcoin crypto wire transfer giftcard charged bank card codes crew imposter surprise complaint complaints secuestrado secuestrados retiene retienen retenido retenidos retencion sueltan liberar devuelven robaron robar secuestraron llevaron desaparecio desaparecieron rescate robo amenaza amenazas chantaje exigen exigencia descargar descargan carga entrega entregan entregar entregaron entreguen llegaron aparecio estafaron fraude dinero efectivo banco tarjeta transferencia giro pague cobro cobros codigo denuncia queja hijack holding withholding extorting robbed scammers scamming prevented taken hiked payment impostor dispatchers quejarse retenidas retenida secuestro guardan obligan descarguen billetes duplicaron estafado presion withhold refusing whereabouts kidnapped locked lockedout release demands forcing scammer police threats keeping amenazan retener retenernos extorsion retuvo quedarse robado retenerme enganaron strangers stranger impersonator impersonating posing defrauded swindled extortionate estafador estafadores enganado suplantador suplantacion engano timaron chofer urgent emergency scared danger pin passcode contrasena alerta urgente urgencia peligro socorro auxilio miedo amenazaron emergencia policia clave stole vanished robbery robber bandit kidnapping defraud swindle ghosted extorsionaron desaparecen asalto hurto escaparon desaparecidos code",
    near: "more now door wait waiting price higher changed doubled outside stuff things truck pay paid money bill extra mover movers company furniture belongings shipment different driver bad calling mas ahora cambio piden cobran cobrar ropa camion cosas pagar llamaron conductor pago empresa factura equipo quieren aqui",
    pairs:
      unsigned +
      "|" +
      "no me devuelve el anticipo|deposit back from|booking deposit back|money back from the mover|deposit back after cancelling|deposito de la empresa de mudanzas de vuelta|moving company will not return|moving company kept|mover will not return|movers will not return|back from the movers|deposit back from my mover|mover kept my|movers kept our|refund from the movers|will not return my things|no me devuelven el anticipo|wont release|wont deliver|wont unload|wont return|refuse to|refusing to|no delivery|no show|holding my|keeping my|took my|took off|pay now|more money|more cash|extra cash|demand payment|gift card|sent money|paid already|charged twice|unauthorized charge|new price|raised the price|bill doubled|different company|showed up|truck outside|another truck|wrong truck|wrong company|new crew|someone else|at the door|at delivery|at pickup|no me entregan|no quieren|no sueltan|no descargan|no entregan|no llega el camion|llevaron todo|mas dinero|cobrar mas|cobran mas|precio cambio|subio el precio|cargo extra|cargo a mi tarjeta|tarjeta de regalo|otro camion|otra empresa|camion aqui|quieren dinero|antes de entregar|en la entrega|pague dos veces|wont give|wont hand|doesnt match|does not match|unfamiliar crew|different crew|not the driver|one time password|one time passcode|pin code|verification code|gift cards|until i pay|unless i pay|unless we pay|more than we agreed|give me my|give us our|give it back|keep my belongings|drove away|holding everything|where is my truck|no conozco|no conocen|no me dan|no me dejan|se quedan con|quedarse con|se fueron con|no me quieren|no me devuelven|no me sueltan|sin entregar|codigo del banco|dinero ahora|debit card|credit card|card charge|tarjeta de credito|unauthorized payment|pressure to pay|have to pay now|need money now|require cash|demand more|cant have my|get my belongings|holding my shipment|changed price|want more money|charge i didnt make|sent a verification|cargo no autorizado|piden mas|se niegan a|me piden un codigo|piden dinero|mas efectivo|cobraron dos veces|payment request|transferencia urgente|unauthorized card|something i didnt pay|they need a code|extra charge|another charge|costs more|charge at the door|didnt agree|new charge at delivery|cobro adicional|costo extra|added a fee|added another|verify code|they want a code|verification number|unauthorized transfer|sign under pressure|want extra|more than the quote|more than quoted|more than the estimate|more than agreed|want twice|twice as much|get my stuff back|give my stuff back|bring my things back|wont give back|get our things back|return our things|bajo presion|precio pactado|me cobran el doble|no es de la empresa|no es de la compania|no es mi camion|la matricula no coincide|chofer diferente|se hacen pasar|se hizo pasar|deposit scam|have my stuff|have our things|stuff back|pay to get|gave out|sent me a code|asking for a code|confirmation code|shared my pin|wont let|they took our|took our money|get it back|paid a deposit|tell them a code|share the code|giving them my|no los reconozco|me piden la clave|mande una clave|sin mis cosas|tienen mis cosas|que hago ahora|me dejaron sin|se llevaron mi dinero|me enviaron un codigo|left with my|left with our|left with all|drive away with|ran off with|took our|took everything|they have all|cannot get my|cant get my|wants another|they want more|their price|se fue con|no contestan|se han ido con|no responden|tienen todo|perdi contacto|no aparece el camion|donde estan mis cosas|donde esta el camion|name changed|unannounced change|move went up|price went up|mas alto|han subido|me subieron|exigen mas|holding it|wont bring|van never|truck never|never came|never showed|didnt show|not showing|wont show|not picking up|who is on my truck|unauthorized debit|driver left|the truck is gone|they want another|dollar amount changed|the price is higher|change the price|higher price|double the price|demanded payment|help me now|help now|urgente ahora|ayudame ahora|where is the truck|truck is missing|shared a code|share a code|cant get my boxes|cant get our|cant get it back|cant get my things|name on the truck|la camioneta tiene otro nombre|me estafo|estafo el|perdi dinero|me estafo el transportista|revised written estimate|rescission of old estimate|supplemental estimate|blank estimate|mostly blank|blank document|estimate after|change my estimate|replace my estimate|another estimate to sign|partly loaded|partially loaded|halfway through loading|load already started|already loaded|loading has started|loading already started|new quote after|estimate went up|cubic feet added|extra cubic feet|revised volume|shipment got bigger|added fees|stairs charge|presupuesto revisado|presupuesto suplementario|presupuesto adicional|suplemento del presupuesto|revision del presupuesto|anulacion del presupuesto|presupuesto en blanco|otro presupuesto|firme un papel en blanco|ya empezaron a cargar|ya cargaron|la mitad en el camion|mas pies cubicos|ocupa mas espacio|aumento de volumen|subieron el costo|cobran de mas|paid twice|presupuesto complementario|estimacion revisada|hoja en blanco|documento en blanco|cargo por un camion|cargo por otro camion|revisaron lo que me|precio revisado|estimado revisado|after loading started|estimate amendment|cambio de presupuesto",
    groups: [
      [
        "mover movers broker transportista mudancero mudanceros mudanzas",
        "back kept refund refunds refunded withheld withholding disappeared devuelven devolvieron reembolso regresan vuelta",
      ],
      [
        "vuelta devolvieron regresaron devolver devuelven reembolsan reembolso",
        "mudanzas mudanceros transportista",
      ],
      [
        "driver truck crew office company mover vehicle workers plate plates camion equipo oficina empresa compania conductores vehiculo conductor personal chofer placa placas camioneta furgoneta",
        "unfamiliar different switched unknown impostor wrong closed mismatch unexpected suspicious distinta distinto diferente desconocido desconocidos otros otro otra raro rara desconocida afuera cerraron desaparecio another",
      ],
      [
        "raised increase increased extra changed doubled tripled changes higher subieron subio duplicaron aumentaron aumento elevan cambio cobrar",
        "price prices money estimate office payment pickup release pay delivery give unload mover movers truck crew bill entregar entrega soltar cobro precio pago dinero mas carga",
      ],
      [
        "wont refused holding keeping away demands demanding wants threatening keeps niegan retener niega quieren quedarse quedar quedan",
        "belongings everything shipment boxes furniture truck stuff cash things code unload release another payment money debit card goods muebles pertenencias cosas objetos carga cajas dinero cargo pago codigo camion",
      ],
      [
        "password passcode pin code codes number cuenta codigo contrasena",
        "asked transfer sent gave wants requesting request share bank asking text msg payment quieren banco piden compartir confirmar pase di mande",
      ],
      [
        "dot usdot number plate truck van carrier company driver cab pickup movers placa placas camion empresa numero conductor chofer camioneta mover broker transportista furgoneta",
        "wrong suspicious mismatched match different fake strange unexpected unmarked raro coincide distinta diferente falso falsa sospechoso desconocida distinto another changed otro otra cambio",
      ],
      [
        "asking wants demanding payment more higher pagar pidiendo cobrando cobrar cobran pague elevado elevan",
        "bring deliver release cash agreed quote estimate charges extra amount double triple twice return doubled price before truck doble mas pactado acordado devolver entregar entrega descargar",
      ],
      [
        "asked ask asking requesting insists pressure demanded said told wants need needs tomen pidio piden solicitaron exigen mandar",
        "code pin passcode codes transfer payment money funds zelle venmo cash wire password codigo dinero clave transferencia banco contrasena numero pagar efectivo",
      ],
      [
        "higher doubled changed up twice tripled increase raised larger jumped ballooned mas alto duplico subieron aumento",
        "price bill cost charges fee presupuesto costo precio monto cobro tarifa factura",
      ],
      [
        "driver unknown strangers someone unfamiliar different strange other another placa distinto desconocida otro equivocada cambiaron",
        "plate plates truck crew arrived van pickup vehicle cab name number company conductor chofer camion camioneta empresa numero entregan vehiculo",
      ],
      ["already partly partially halfway", "loaded loading"],
      [
        "estimate estimates quotation quote price prices bill charges",
        "rescission rescind void cancelled revised amendment amend supplemental revision blank replacement replace sign signing signed signature",
      ],
      [
        "estimate estimates quote price payment bill fee cost money charge",
        "loading loaded unload",
      ],
      [
        "added revised extra more greater increased doubled larger raised another changed",
        "cubic volume ft3 cuft",
      ],
      [
        "presupuesto cotizacion precio tarifa cargos",
        "anulacion revision suplemento nuevo nueva revisado revisada cambiaron cambian cambia firmar firme firmaramos firmamos firmado adicional blanco cargar cargaron suplementario",
      ],
      ["agregaron anadieron cambio aumentaron aumento aumentan mas", "cubicos volumen espacio"],
      [
        "sign signed signing blank rescission revised firmar firme blanco",
        "paper document form contract paperwork estimate presupuesto formulario papel documento contrato",
      ],
      [
        "stairs shuttle carry escaleras transbordo",
        "added extra fee fees charge charges cost additional cargo adicional cobran cobraron cobro",
      ],
      ["added extra additional increased revised more", "cu ft3 cuft"],
      ["twice double", "paid charged"],
      [
        "firmar firme anular nuevo nueva revisada cambio complementario",
        "estimacion estimado cotizacion",
      ],
    ],
  },
  {
    key: "weight",
    group: "whatHappened",
    en: ["Check a weight ticket", "Compare weights and prepare a question about reweighing."],
    es: [
      "Revisar un comprobante de peso",
      "Compara los pesos y prepara una pregunta sobre otro pesaje.",
    ],
    scope: "both",
    terms:
      "weight weights lbs lb pounds pound scale scales weigh weighing weighed reweigh reweighing heavy heavier tare gross net axles peso pesar pesos pesa pesado pesaron pesaje repesaje bascula balanza taras tara libras libra kilos kilograms kilogram kg hundredweight reweighted pesados",
    near: "ticket tickets certified slips unloading boleta boleto certificado comprobante",
    pairs:
      "weigh station|weight ticket|by weight|new weight|scale ticket|heavy load|too heavy|changing weight|truck weight|pesa mas|de peso|de bascula|cambia el peso|de pesar|pesar de nuevo|re weigh|re weighing|scale slip|on a scale|loaded weight|por peso|cantidad de libras|empty truck|empty weight|weight of|gross weight|re weighed|weighed again|tare weight|empty trailer|weight change|peso bruto|camion vacio|pesar la carga|pesaron la carga|pesar mis cosas",
    groups: [
      [
        "weight weights weigh unloaded tare empty loaded reweigh heavier full weighing peso lleno vacio bruto neto",
        "tickets ticket gross balance slip weightticket truck carga camion boleto comprobante guia",
      ],
      [
        "truck ticket tickets load loaded unloading loading before after scale gross",
        "weighed weighing reweigh tare weight",
      ],
    ],
  },
  {
    key: "claims",
    group: "whatHappened",
    en: ["Missing or damaged things", "List losses and prepare a letter for the carrier."],
    es: [
      "Algo falta o llegó dañado",
      "Haz una lista de pérdidas y prepara una carta al transportista.",
    ],
    scope: "both",
    terms:
      "claim claims damage damaged broke broken cracked smashed crushed scratched ruined missing loss lost compensation replacement deadline reimburse reimbursement receipt inventory reclamo reclamos reclamacion reclamaciones danos dano danaron danado danados danadas rompieron rota rotas roto rotos falta faltan faltante faltantes perdido perdi perdio perdieron perdida perdidas extraviado extravio rayada aplastada indemnizacion compensacion plazo torn chipped shattered tear drenched wet dented gone desaparecido falto faltaron rompio estropeado estropeada manchada soaked waterlogged squashed stain stained quebrado quebrada quebrados quebradas rayado abollado abollada rasgado mojada mojado humedo rajada estropeados averiado reclaman reclamar robado manchado manchados abolladas doblada astillada astillado manchadas maltratado",
    near: "furniture boxes box lamp sofa glass scratch fragile muebles caja cajas lampara mesa left",
    pairs:
      "make a claim|file a claim|claim deadline|broke my|not arrive|didnt arrive|never received|missing boxes|missing box|lost box|lost items|broken furniture|scratched furniture|damage report|cargo claim|no llego|no llegaron|a los muebles|llego mal|en mal estado|preparar una carta|perdieron mi|missing after delivery|not all|didnt get|wont replace|showed up broken|parte rota|despues de la entrega|falta algo|no aparece|got off the truck|came back damaged|got soaked|water damage|fell off|after unloading|never made it|not delivered|no aparece mi|no llegaron todas|faltan algunas|cajas humedas|came off|fell apart|no esta en la entrega|me lo trajeron roto|didnt get all|no esta mi|lost or damaged|dropped my|cant find my|cant find the|cannot find my|cant find our|no encuentro mis|no encuentro mi|cant find|cannot find|no encuentro|couldnt find",
    groups: [
      [
        "broken scratched cracked torn crushed ruined missing damage damaged lost gone shattered tear fewer reclamar rotas rotos falto falta faltan danado dano perdida estropeada rompieron perdido only incompleto faltaron",
        "items arrived delivery unload movers unpacked furniture boxes possessions shipment stuff lamp television property things piece pieces everything bed couch sofa box dresser rug mesa silla entrega muebles cajas llegaron cosas articulos objetos inventario",
      ],
      [
        "only lost broken missing late fewer damaged damage scratch dent scratched wrong torn falta faltan perdida perdieron perdido danado roto quebrada",
        "chairs tables items lamps cartons shipments chair appliance truck boxes rugs mesas sillas cajon mesa silla aparatos cajones lamparas tv television muebles mueble",
      ],
      [
        "broke broken shattered missing scratched damaged",
        "loaded loading unloaded unloading delivered movers mover shipment truck",
      ],
    ],
  },
  {
    key: "company",
    paired: office,
    group: "before",
    en: ["Check a mover", "Compare the company, carrier and payee with independent records."],
    es: [
      "Verificar una empresa",
      "Compara la empresa, el transportista y el beneficiario con registros independientes.",
    ],
    scope: "standalone",
    terms:
      "trust trustworthy recommend reputable legitimacy legit legal licensed licence license mover movers broker brokers carrier carriers authority registration usdot dot fmcsa utc phg permit payee redflags verificar comprobar confiable confianza estafa empresa empresas permiso permisos autorizado autorizacion licencia transportista intermediario registro registrada reputacion licensing legitimate registered illegitimate dotnumber verifico contratista mudancero mudanceros hire hiring contratado contratar licencias mueve transportistas intermediaria corredor mc usdotnumber",
    near: "company companies scam safety service washington mudanza mudanzas compania seguros segura pagar firms hired screening choice recommendations transportan",
    pairs:
      termsInWriting +
      "|usando el nombre|usan el nombre|con el nombre de otra empresa|" +
      "check a mover|verify a mover|mover license|movers license|moving company|moving companies|moving license|transport company|motor carrier|moving broker|check license|check registration|department of transportation|us dot|red flags|look up|permit number|license number|background check|who moves|empresa de mudanzas|de la compania|de la empresa|de mudanza|empresa confiable|quien transporta|buscar empresa|antes de contratar|quien hace la mudanza|who is moving|mover insurance number|validar empresa|como verificar|a quien contrato|contratar empresa|record search|safer web|mc number|carrier number|verify an mc|license plate number|business number|us dot number|ver el registro",
    groups: [],
  },
  {
    key: "math",
    group: "before",
    en: [
      "Check charges and credits",
      "Compare a list with the written total. Keep the deposit separate.",
    ],
    es: [
      "Revisar cargos y descuentos",
      "Compara la lista con el total escrito. Separa el depósito.",
    ],
    scope: "standalone",
    terms:
      "arithmetic math numbers itemization itemized charges fees credit credits discount deposit subtotal sum add total estimate quote duplicated duplicate receipt lineitems aritmetica calculo montos suma sumar suman cuadran cargo cargos cobrado cobrada credito creditos descuento descuentos duplicados repetidos anticipo deposito presupuesto desglose cotizacion factura discounts surcharge subtracted added charge itemize duplicates overcount breakdown addition duplicado sumando restan restar deposits depositar reembolso sumaron contaron cobrados",
    near: "payment bill invoice price amount error repeated list count cantidad costo precio cuenta pago number",
    pairs:
      "add up|adds up|line item|line items|double counted|do the math|check the math|check charges|extra fees|balance due|deposit request|sumar cargos|revisar los cargos|comprobar la suma|no cuadra|no coincide|cuanto suma|cargos duplicados|precio total|total escrito|cuanto suman|listed twice|charged for the same|charged twice in|two times|discount twice|double charge|on the quote|on the estimate|wrong total|quoted price|doesnt add|math error|total diferente|dos veces en|cargos repetidos|esta incluido|la suma|take deposits|require a deposit|how much deposit|pagar el deposito|cost errors|calcular el total|contaron dos veces|cobrado dos veces",
    groups: [
      [
        "discount total price itemized quote estimate credits credit sum charge invoice numbers fees deposits costs deposit descuentos presupuesto cargos montos deposito recibo",
        "twice difference duplicate listed repeated missing corrected wrong match agreed quoted fee include calculation faltan suma cambia diferencia coinciden dos doble",
      ],
      [
        "sumado cobro sumaron cobraron sumo montos duplicaron cobradas",
        "caja objeto veces numero lista linea recibo",
      ],
    ],
  },
  {
    key: "rate",
    group: "before",
    en: ["Check a rate", "Try an hourly or mileage rate and see what to ask about pricing."],
    es: [
      "Calcular una tarifa",
      "Prueba una tarifa por hora o por milla y consulta qué preguntar sobre el precio.",
    ],
    scope: "both",
    terms:
      "rates rate hourly mileage pricing volume cubic feet minimums minimum increments tarifa tarifas cubico cubicos kilometraje volumen minimo minimos overtime fuel quarterhour minute minutes billing allowance threshold horas combustible recargo hora jornal tarifario",
    near: "comparison compare price hours cost labor worker mile distance fee calculate estimate milla millas trabajadores precio calcular costo",
    pairs:
      "per hour|by the hour|per mile|price per|cost per|cost of labor|hourly rate|compare rates|rental rate|by volume|by distance|por hora|por milla|por volumen|pie cubico|calcular la tarifa|by the minute|per worker|per person|per gallon|per mover|per day|per trip|per kilometer|how they bill|rental price|labor charge|costo por|por kilometro|por cada hora|por persona|por galon|por dia|por trabajador|hour of labor|minimum charge|crew overtime|overtime pay|por millas|precio por|hora de trabajo|costo de la hora|por cada persona|por cada milla|por cada trabajador|per hundred pounds|cada hora|media hora|por media|each half hour|per half hour",
    groups: [
      [
        "hour hours hourly minute mile miles distance worker workers crew mover billed labor gallon hora milla millas galon kilometros horas cuadrilla equipo trabajador ayudante trabajo",
        "price charge charges costs cost estimate extra additional overtime minimum rate rates per quote priced calculate cuesta costo precio minimo cobrar cobran tarifa por adicional adicionales",
      ],
      [
        "hour hours mile miles person day gallon half minute hora horas milla millas persona trabajador galon dia minuto",
        "per each cada monto cuesta cobran vale tarifa",
      ],
    ],
  },
  {
    key: "coverage",
    group: "before",
    en: ["Coverage for a loss", "See how a protection choice could affect a fictional loss."],
    es: [
      "Protección por pérdida",
      "Mira cómo una opción de protección puede afectar una pérdida ficticia.",
    ],
    scope: "standalone",
    terms:
      "insurance insure coverage covered cover valuation liability protection deductible cobertura seguro seguros asegurado valor valoracion responsabilidad proteccion cubre cubren cubierto deducible insured policy asegurados reponer compensan cubiertos",
    near: "loss option belongings damage value pound full pounds paid perdida cosas danos opcion completa libra perdidas",
    pairs:
      "full value|released value|replacement value|release value|per pound coverage|value protection|stuff covered|loss coverage|si se pierde|valor declarado|cuanto cubre|valor completo|proteccion de mis cosas|cobertura de perdidas|a pound|per lb coverage|cents per|cuanto pagan|valor liberado|valor de reposicion|por libra|proteccion total|danos cubiertos|responsabilidad por danos|insurance for|mover insurance|insurance included|cubren los danos|me cubre|me cubren|cubren un|cobertura por|se hace responsable|full price|replace a broken|if they break|pagan por cada|por cada libra|replace the value|lost or destroyed|if they lose",
    groups: [
      [
        "pound lb item weight value dollars cents libras libra pieza kilo centavos valor",
        "claim insured insurance release released replacement coverage compensation pay liability cover replace seguro cubre cobertura danos perdida responsabilidad pagan",
      ],
      [
        "insurance insured coverage liability covered insure policy valor cubren cubre seguro indemnizan proteccion",
        "included movers company mover damage items belongings carrier pay additional value charge replace loss broker roto danos danado rotos danados mudanza empresa incluye pagar proveedor",
      ],
      [
        "reimburse replace pay refund insured replacement full value seguro pagan indemnizan",
        "broken loss damage damaged price pound liability goods repair libra pieza danos perdida rota roto",
      ],
    ],
  },
  {
    key: "mail",
    group: "atHome",
    en: [
      "Mail and address changes",
      "Check forwarding, an unexpected notice or who needs a separate update.",
    ],
    es: [
      "Correo y cambio de dirección",
      "Revisa el reenvío, un aviso inesperado o a quién más tienes que avisar.",
    ],
    scope: "both",
    terms:
      "mail mailbox postal post usps forwarding forward forwarded address addresses registered voters ballot voter voting elections dol dmv irs tabs roommate coa acp postcard subscriptions postoffice correo cartero correos buzon reenvio reenviar reenvian direccion direcciones domicilio correspondencia carta cartas aviso votante votantes voto confidencial vehiculo renew licenseplate licenceplate",
    near: "notice private protected confidential license drivers id registration vehicle unexpected tax benefits update change house code inesperada privada cambiar cambio actualizar conducir tarjeta matricula nombre",
    pairs:
      "change of address|change my address|change address|find the post office|post office address|new address|mailing address|post office|zip code|po box|missing mail|my mail|letter about|postal service|mail scam|private address|address on|address confidentiality|vehicle registration|voter registration|property tax|drivers license|driver license|wa id|real id|no me llega el correo|cambio de domicilio|cambio de direccion|reenviar el correo|carta inesperada|registro de votante|licencia de conducir|direccion confidencial|actualizar datos|car registration|registration address|change registration|informed delivery|private location|licencia de manejar|licencia de conduccion|mi correo|postal change|dmv address|personal address|postal mail|renew my id|mi direccion|cambio de licencia|where im going|dont want my address|se sepa|sin revelar|direccion secreta|secret address|proteger mi ubicacion|keep it private|postmaster|cartas para|mail for someone|mail for another|letters for someone",
    groups: [
      [
        "address update change register mail moved confidential cambiar direccion actualizar registro licencia",
        "post postal personal mailbox forwarding notices voter license id driver drivers car taxes registration coa carta vehiculo carro conducir auto manejar electoral confidencial",
      ],
    ],
  },
  {
    key: "utility",
    group: "atHome",
    en: [
      "Utilities and surprise calls",
      "Find who to call about power, water and other service changes.",
    ],
    es: [
      "Servicios públicos y llamadas sospechosas",
      "Busca con quién hablar sobre la luz, el agua y otros servicios.",
    ],
    scope: "both",
    terms:
      "utility utilities power electricity electric electrical sewer water gas spu scl pse puget disconnect shutoff hydro meter energy garbage luz electricidad electrica agua servicios alcantarillado basuras publicos energia corte cortar medidor lights medidores apagon cancelar",
    near: "trash bill biller account stop start light transfer heat close municipal scam suspicious cancellation heating called factura cuenta abrir cerrar llamada sospechosa sospechoso servicio calls",
    pairs:
      "city light|seattle public utilities|puget sound|power company|electric bill|electricity bill|water bill|gas bill|utility bill|garbage account|shut off|turn off|service cutoff|start service|stop service|utilities scam|cortar la luz|cortar el agua|compania electrica|servicios publicos|cuenta de agua|factura de gas|cobro de luz|de gas|cambio de servicio|turn my lights|switch service|utility fraud|public utilities|corte de servicio|factura de la luz|factura de agua|cerrar la cuenta|cortarme el gas|sewer charge|gas company|power on|keep the lights|turn the power|keep my lights|lights off|keep our power|turn the lights|turn off my|me van a cortar|me cortan la luz|surprise calls|call from the utility|utility calls|electric service|water service|scam calls|llamadas sospechosas|llamadas de servicios|water and trash|water and garbage|garbage service|trash service|trash bill|puget sound energy|cortar el servicio|amenaza de corte|utility rate|utility rates|tarifa de luz|service start|start my service|transfer service|service change|compania de luz|need power|need electricity|power at my new",
    groups: [
      [
        "electricity power energy water utilities utility heat sewer pse gas lights disconnect agua electricidad luz electricas electrica publicos",
        "charge cut cutoff shut account threatening threat bill bills unexpected notice urgent scam fraud final transfer close call payments company collections text suspicious amenaza pago cortar fraude factura cobrar compania cobro quieren corte cortarme cuenta sospechosa",
      ],
      [
        "utility utilities gas electricity heat water lights power company energia agua luz electricidad medidor",
        "keep switch shut off stop cut called disconnect disconnected disconnection demanded demands impaga quitar quitarme amenazan corte suspender baja alta",
      ],
      [
        "water sewer wastewater utility gas electric heat municipal city power citylight public luz ciudad agua alcantarillado",
        "garbage trash collection recycling basura residuos servicios pague cuenta electricidad",
      ],
    ],
  },
  {
    key: "inspect",
    group: "atHome",
    en: ["Rental condition and keys", "Check a room and record damage before exchanging keys."],
    es: [
      "Estado de la vivienda y llaves",
      "Revisa un espacio y anota los daños antes de entregar las llaves.",
    ],
    scope: "both",
    terms:
      "rental renter tenant landlord tenancy lease apartment home inspection walkthrough checklist scratches wall holes keys alquiler inquilino inquilina propietario arrendador renta apartamento vivienda inspeccion inspeccionar desperfectos llaves llave paredes walls drywall flooring carpet leaky leak rent mold pared arrendamiento desperfecto pisos inquilinos casero ventana leaseholder arriendo departamento departamentos gotera habitacion alfombra grifo llavero mancha manchas arrendadora duena",
    unless:
      "movers|mover|moving company|moving broker|rental truck|rental van|truck rental|mudanceros|empresa de mudanzas|camion de alquiler",
    near: "flat photos damages paint scratch condition house room stains damage floor security deposit dent worn fotos suelo danos pintura deposito nuevo",
    pairs:
      "rental home|rental house|rental apartment|damage to the apartment|damage in apartment|damage to my apartment|damage to the wall|security deposit|my landlord|move in checklist|move out checklist|return keys|give back keys|wall has|final inspection|rental damage|condition report|stained carpet|devolver las llaves|del alquiler|en el apartamento|deposito de seguridad|vivienda de alquiler|entrega de llaves|counter scratched|wall damage|damage to the unit|existing damage|when i moved in|when i move in|at move in|damage before|documenting condition|estado de la casa|antes de mudarme|foto del piso|danos existentes|estado de la vivienda|deposito del alquiler|entregar las llaves|rental deposit|housing deposit|lease deposit|property manager|walk thru|tenant rights|landlord keys|dueno de la casa|dueno del piso|dueno del departamento|mudarme a la casa|nuevo piso|rental with my landlord",
    groups: [
      [
        "rental lease apartment house unit room counter floor bathroom carpet wall window landlord tenant rent deposit vivienda alquiler inquilino casero apartamento pared suelo piso arriendo",
        "marks damage photos return scratch scratches scratched stains cleaning holes refund broken damaged condition existing key deposito fotos rayada rayado dano danos mancha devolver desperfecto desperfectos rota roto revision registro foto inspeccion",
      ],
      [
        "departamento casa habitacion piso alfombra arrendador dueno duena inquilina propietario manchas ventana",
        "deposito documentos regreso firmar foto llave dano registro revision lista mancha entrega desperfecto",
      ],
    ],
  },
  {
    key: "refund",
    group: "atHome",
    scope: "standalone",
    en: [
      "Rental deposit refund",
      "Compare deductions with what came back. Prepare a request for records.",
    ],
    es: [
      "Devolución del depósito de alquiler",
      "Compara los descuentos y lo que recibiste. Prepara una solicitud de comprobantes.",
    ],
    terms: "deductions retenciones deducciones",
    near: "tenant renter inquilino rental landlord apartment propietario casero garantia reembolso",
    pairs:
      "deposit reconciliation|rental deposit dispute|fee instead of a security deposit|fee in lieu of a security deposit|cuota en vez del deposito|cuota en lugar del deposito|move out deductions|renters refund|landlord refund|move out statement|descuentos al salir|deducciones al mudarme|garantia del alquiler",
    groups: [
      [
        "deposit deposits deposet deposite depoist depsit depsosit depost depsoit diposit depostit depositt depositos deposito deopsito depostio depsito depocito fianza garantia",
        "back kept keep keeping return returns returning returned shorted short changed withheld withhold withholding deduct deducted deducting deductions deduction refund refunds refunded refunding missing retained charges cleaning carpet statement letter damages dispute disputa devuelto devuelveme regresado devuelven devuelvan devuelve devuelvo devolvieron devolvio devolver devolverme devolucion reembolso reembolsaron reembolsan reembolsar regreso regresan regresar regresen recuperar recupero recuperarlo recuperacion cobro cobraron retenido retuvo retienen quedaron queda quedo quitado quito descuentan descuento descuentos descontaron desconto limpieza deducciones",
      ],
      [
        "landlord landlords landlady rental tenant tenants lease apartment renter renters inquilino arrendador arrendadora casero casera propietario propietaria alquiler vivienda arriendo apartamento departamento",
        "deduction deductions withholding refund refunded reembolso reembolsar deducciones reembolsaron descuentos descontaron",
      ],
      ["deposit deposito fianza", "moveout vacated sali salida dejar deje entregue desocupe"],
      ["deposit deposito fianza", "where donde llego llegaba llega reclamacion falta recibimos"],
      ["fianza garantia deposito", "pagado pagaron devuelves reintegro reintegran"],
      [
        "moved vacated desocupe sali",
        "cleaning carpet deductions withheld limpieza alfombra danos",
      ],
    ],
    unless:
      "truck|trucks|van|vehicle|trailer|mover|movers|driver|moving company|moving broker|broker|company|crew|moving quote|quote|estimate|moving estimate|moving van|moving firm|booking|mileage|u haul|uhaul|penske|rental car|impostor|scam|fraud|fake|scammer|wire transfer|gift cards|gift card|delivery|pickup|card number|code|camion|camioneta|furgon|conductor|chofer|empresa de mudanzas|empresa de mudanza|transportista|mudancero|presupuesto|anticipo|reserva|estafa|falso|codigo|instalments|installments|payment plan|upfront|monthly|move in costs|move in deposit|cuotas|mensualidades|a plazos|by force|holding my belongings|my boxes|mis cajas|tour|showing|before seeing|without seeing|new deposit|pay rent|pet deposit|how to pay|how do i pay|move in fee|before i move in|how much|payment receipt|bank deposit|direct deposit|usps|add up|add these|arithmetic|sumar|total de cargos",
  },
  {
    key: "housing",
    group: "atHome",
    scope: "standalone",
    en: [
      "Rent and housing help",
      "Find shelter, review a notice or ask about rent and move-in costs.",
    ],
    es: [
      "Ayuda con el alquiler y la vivienda",
      "Busca refugio y consulta avisos, alquiler o gastos de entrada.",
    ],
    terms:
      "housing homelessness homeless desalojo eviction desahucio edra trao refugio shelter albergue tenants reubicacion relocation displaced displacement indigente 211 renters rent tenant inquilino alquiler arriendo vivienda",
    near: "landlord lease apartment house home deposit rental bills sleep late money seattle washington ayuda renta casa arrendador propietario casero deposito dormir dinero plazo",
    pairs:
      "king county tenants|pay rent|rent help|rent assistance|tenant hotline|tenants hotline|renting in seattle|renters helpline|renting help|tenants rights|tenant rights|eviction help|housing help|moving assistance|housing assistance|housing aid|help paying|relocation funds|housing costs|renting an apartment|ayuda de vivienda|ayuda para la vivienda|ayuda al inquilino|vivienda en seattle|subsidio de vivienda|inquilinos de seattle|ayuda con el alquiler|ayuda con la renta|apoyo para la vivienda|gastos de vivienda|derechos del inquilino|seattle renters|seattle tenant|entrar a vivir|coste de entrada",
    groups: [
      [
        "rent tenant tenants rental renters renter housing lease apartment homeless shelter vivienda renta alquiler inquilino arrendatario apartamento",
        "help assistance money aid legal rights helpline fees notice attorney leaseholder benefits eviction dinero pagar preguntar derechos ayuda costo abogado legal aumento",
      ],
    ],
  },
  {
    key: "overnight",
    group: "atHome",
    en: [
      "Last look and first night",
      "Check the rooms and pack a bag for the wait before delivery.",
    ],
    es: [
      "Último repaso y primera noche",
      "Revisa los cuartos y prepara una bolsa para esperar la entrega.",
    ],
    scope: "both",
    terms:
      "overnight tonight essentials toiletries medicines medication charger chargers pajamas sleeping sleep bedtime tomorrow pets kids baby diapers bag night noche dormir esenciales repaso cargador medicinas medicamentos mochila bolsa bebes ninos mascotas forgotten bedding suitcase toothbrush blanket retrasado esperar maleta cpap pillows panales medicamento cepillo olvidar quedarme olvidarme",
    near: "last final check through walk forgot before leaving arrive delay delayed bed pillow with me need ready rooms ultimo salir antes llegada demorada olvide llevar conmigo vacia primera cama",
    pairs:
      "first night|first day|last look|before leaving|before the truck|before delivery|last walkthrough|empty house|last check|forgot something|walk through|keep with me|keep on me|where will we sleep|missing charger|before i leave|bag of essentials|delivery delayed|primera noche|ultimo repaso|antes de irme|antes de salir|antes del camion|antes de la entrega|que llevar conmigo|que me falta|camion llega manana|revisar antes|before our boxes|before my things|before my furniture|before the movers|arrive first|arrive early|overnight bag|first evening|last time|final check|one last|before handing|lock the door|leave behind|lo ultimo|ultima vez|antes de cerrar|olvide algo|antes de entregar la casa|la primera noche|hasta que llegue|bring my medicine|leave anything|left behind|forget something|forgot anything|nothing left|forget anything|before my truck|before the delivery|olvidar algo|olvidar nada|no olvidar|al salir|llega despues|antes que el camion|llegar primero|antes que mis muebles|primer dia|sin las cajas|sin la cama|antes de que llegue|llegamos antes|first morning|without my things|before they come|night one|before they get here|bed is still|bed on the truck|bed in the van|before my bed",
    groups: [
      [
        "before prior last final exit leave leaving overnight arrival wait antes ultimo esperar todavia espera",
        "keys rooms bedtime clothes medicine equipment door truck children boxes need handoff house apartment place cerradura llaves casa puerta noche vivienda revisar entrega llegar",
      ],
    ],
  },
  {
    key: "parking",
    group: "prepare",
    en: [
      "Parking and street permits",
      "Check the curb, temporary signs and where a container can go.",
    ],
    es: [
      "Estacionamiento y permisos",
      "Revisa el espacio en la calle, las señales temporales y los contenedores.",
    ],
    scope: "both",
    terms:
      "parking park curb street sdot space signage signs container containers pod pods sidewalk cones loading placard reservation estacionamiento estacionar aparcar parqueo parquear calle letreros senales senalizacion acera contenedor contenedores estacionarse sign spaces curbside lane reserving meters reserve reservar estaciona ocupar curbs hydrant letrero rotulo senal apartar parquimetro vado tow towing towaway conos valla parquimetros",
    near: "ticket temporary no rental spot meter permit truck reserva espacio permiso temporal zona camion",
    pairs:
      "moving permit|no parking|street parking|parking ticket|parking signs|right of way|street use|reserve a spot|loading zone|on the street|parking permit|curb space|parking for|for a moving truck|permiso para estacionar|en la calle|reservar estacionamiento|no estacionar|zona de carga|reservar un espacio|senales temporales|street permit|moving van permit|parking a|reserve the curb|en la via|espacio para el camion|camion de mudanzas en la calle|via publica|permiso de calle|al frente de mi casa|truck permit|truck parking|occupy the street|car lengths|meter hood|hold a space|loading only|permit for the truck|permit for a truck|permit for the moving|carga y descarga|lugar para el camion|tow away|no stopping|restricted zone|street sign|no standing|vehicle permit|loading bay|out front|fire lane|prohibido estacionar|permiso de via|cierre de calle",
    groups: [
      [
        "street streets spot parking curb park reserved reserve signs space sidewalk lane curbside estacionar aparcar reservar sitio permiso calle",
        "pod truck permit sign no temp temporary rental moving container van trailer apartment public vehicle pods camion estacionamiento permisos carga descarga contenedor temporal zona alquiler via",
      ],
      [
        "permit permits signs ticket meter parking street spot reservation space curb stop lane letrero permiso sitio senal espacio permisos zona parquimetro",
        "truck van moving pod trailer container temporary use commercial loading tow camion mudanza carga descarga contenedor furgoneta temporal reservar estacionamiento calle",
      ],
    ],
  },
  {
    key: "packing",
    group: "prepare",
    en: ["What can go in a box?", "Check restrictions and things to carry yourself."],
    es: ["¿Qué puedo empacar?", "Revisa restricciones y qué conviene llevar contigo."],
    scope: "web",
    terms:
      "pack packing packed restrictions prohibited forbidden flammable batteries battery lithium aerosols aerosol chemical chemicals propane gasoline ammunition fireworks liquids hazardous restricted allowed empacar embalar embalaje paquetes baterias bateria pilas pila litio aerosoles gasolina propano peligroso inflamable quimico quimicos restricciones prohibido permitido dangerous volatile explosive compressed ebike mower perishables firearms oxygen firewood explosivos liquidos inflamables prohibidos peligrosos peligrosas hazmat aquarium houseplants pressurized inhaler extinguishers plantas acuario perecederos cilindros polvora pirotecnia",
    near: "boxes box paint truck safe plants papers medicine documents take bring load move van food packers ship caja cajas pintura camion puedo llevar cosas mudanza",
    pairs:
      "can i pack|can i move|can i ship|cant go|can movers take|will movers take|go in the box|goes in the box|can i bring|in a box|in the box|packing restrictions|what can i pack|puedo llevar|puedo empacar|en la caja|en el camion|debo llevar|no se permite|que puedo meter|can i load|can i put|can i carry|what is safe|what is allowed|what items|movers refuse|not allowed|gas can|drain my|wont take|wont move|pack a box|puedo transportar|que permiten|que se puede llevar|en cajas|puedo meter|aceptan las|can movers carry|allowed in boxes|carry it myself|will the mover take|will the movers take|movers take|mover take|can they take|allowed on|power bank|gas tank|motor oil|in my boxes|puedo guardar|van en cajas|pueden transportar|no pueden llevar|que acepta|buy more boxes|buy boxes|boxes for|box up|packing boxes|pack safely|en que caja|que caja|como empacar|seal a box|tape boxes",
    groups: [
      [
        "packing pack boxes carry moving movers box load truck restrictions put take van inside can safe transport bring move refuse ship rented empaquetar meter llevar empacar camion aceptar trasladar",
        "paint canister propane liquid gas flammable chemical dangerous aerosols medication medicines cleaning chemicals bottles mower batteries battery allowed food plants oxygen ebike lithium prohibited restricted gasoline ammunition materials hazardous pilas gasolina pintura aerosoles baterias medicamentos quimicos riesgos peligrosos",
      ],
    ],
  },
  {
    key: "cleanout",
    group: "prepare",
    en: [
      "Donate, recycle or dispose",
      "Find local options for paint, batteries, bulky items and more.",
    ],
    es: [
      "Donar, reciclar o desechar",
      "Busca opciones locales para pintura, pilas y artículos grandes.",
    ],
    scope: "standalone",
    terms:
      "donate donation donations giveaway recycle recycling disposal dispose discard hazardous hazmat trash junk waste unwanted landfill dump dumpstation cleanout mattress bulky litter oil donar donacion reciclar reciclaje desechar tirar botar basura desechos residuos vertedero colchon chatarra electronics leftovers junkyard goodwill reused scrap leftover basurero colchones trastos escombros microwave freezer refrigeration appliance appliances ecycle ecycling compost ewaste reciclables electrodomesticos microondas nevera frigorifico poda aceite deshago deshacerme deshacerse deshaz regalar donativo reciclan",
    near: "paint old couch furniture clothes garbage batteries removal tips sofa chairs dropoff pintura pilas usada ropa muebles viejo sobrante",
    pairs:
      "recycling crew|recycling pickup|garbage truck|trash pickup|garbage pickup|camion de basura|camion de la basura|colchon usado|recogida de basura|recoger la basura|get rid|throw away|give away|haul away|take to the dump|drop off|dropoff site|old paint|leftover paint|dispose of|waste disposal|recycle batteries|king county waste|transfer station|donate a couch|where can i donate|donde donar|pintura vieja|donde tirar|que hacer con|residuos peligrosos|pilas usadas|take unused|where to leave|throw out|toss out|where to take|dumping site|dispose safely|old furniture|give to charity|give it away|spare furniture|leftover chemicals|colchones usados|punto limpio|donde llevo|donde se llevan|donde dejar|broken appliance|drop it off|ewaste|busted fridge|old appliances|junk removal|drop it|special item pickup|food bank|banco de alimentos|donde regalar|quiero tirar|a quien le regalo|regalar la ropa|used oil|cooking oil|donde va el aceite|me deshago|broken appliances|old bed|donation center|electronics collection",
    groups: [
      ["garbage recycling trash basura reciclaje", "crew truck camion equipo"],
      [
        "throw unwanted unused recycle dump remove dispose pickup accept accepts old leftover leftovers donate donation drop away disposal reciclaje usadas usados sacar tirar donar dejar desechar",
        "paint chemicals mattress cleaners batteries furniture couch clothes junk trash appliance electronics cans carpet fridge garbage solvent propane box boxes donations cardboard aerosol lightbulbs printer television colchon pintura pilas baterias ropa",
      ],
      [
        "drop take disposal dispose recycle trash throw broken old pickup empty household unwanted busted damaged donated used donde viejo vieja dejar usados usada reciclar botar",
        "microwave appliance television electronics mattress couch clothes donation sofa refrigerator freezer tires propane plant lamp fuel computer fan furniture desk sillas nevera microondas cama colchon mueble mesa televisor",
      ],
      [
        "dump donate cleanout dispose recycling recycle charity pickup garbage junk unwanted tossing desecho reciclar regalo viejo vieja usada usado deshago donar regalar donacion dejar",
        "chair chairs table furniture clothes pants shoes couch bed dresser books appliance heater computer printer television ropa cama mueble sofa zapatos camisa lampara aceite muebles mesa libros",
      ],
      [
        "throw donate discard dump dispose haul recycle sell regalar desechar reciclar tirar botar",
        "broken used damaged old chipped scratched dirty cracked spare leftover unused unwanted rejected roto rota vieja viejo usados usado rotas rotos danado danada sucio sucia",
      ],
    ],
  },
  {
    key: "trips",
    group: "prepare",
    en: ["Plan trips and return time", "Work out driving time and miles for one vehicle."],
    es: ["Planificar viajes y devolución", "Calcula el tiempo y las millas para un vehículo."],
    scope: "phone",
    terms:
      "trip trips drive driving roundtrip loads drives route distance duration travel viaje viajes recorridos recorrido duracion vuelta trayecto ruta conducir devolucion returns vueltas furgoneta devolver regreso regresar alquilado alquilada alquilar rentada rentado",
    near: "rental truck van return miles hours time car traffic camion alquiler millas horas tiempo",
    pairs:
      "rental truck|truck rental|rented truck|rent a truck|truck before loading|return time|round trip|how many trips|plan my trips|how many loads|driving time|return the truck|rental van|rental hours|camion de alquiler|viajes en camion|tiempo del recorrido|ida y vuelta|alquilar camion|devolver el camion|cuantos viajes|back in time|truck back|drop off the truck|multiple trips|van rental|regreso del camion|varias vueltas|viajes de ida|km de ida|kilometros de ida|rental return|rental drop off|return the van|return my truck|back to the rental|driving distance|pickup time|camioneta alquilada|camion alquilado|camioneta de alquiler|devolver la camioneta|trayectos de ida|times will i|times do i|trips to|go back and|back the same day|rental end|pick up and return|van back|rental car|another trip|all the trips|multiples viajes|hora de entrega|varios trayectos|dos veces al dia|rent a van|renting a van|rented van|alquile un camion|alquile una camioneta|reserve un camion de alquiler|furgoneta alquilada|alquilar un camion|my rental truck|our rental truck|rented my own truck|rented our own truck|mi propio camion|mi propia camioneta",
    groups: [
      [
        "travel trips return pickup miles drive time duration loads loops driving hora devolucion devolver recorridos vuelta regreso viajes",
        "van car deadline drives truck rental hours traffic vehicles camion furgoneta viaje vehiculos",
      ],
      [
        "trip trips roundtrip drives runs pickup dropoff deadline loops routes return travel driving manejar devolver devolucion regreso entregarlo entregar",
        "miles mileage distance minutes hours how van truck car rental vehicles cargo camion camioneta furgoneta vehiculo alquilado millas kilometros alquiler",
      ],
      [
        "rental truck rentalcar alquilado rentado alquilada alquilamos",
        "back same return deadline time distance driver miles entregar devolver temprano plazo tiempo vuelta",
      ],
    ],
  },
];

export const concerns = [
  {
    key: "pickup",
    terms: "noshow",
    pairs:
      "no show|no one showed up|no one has shown up|no one came to pick up|nobody showed|no one showed|nobody came to get|nobody came to pick up|they never showed up|didnt come to pick up|havent come to pick up|never came to get|didnt show|did not show up|stood me up|late movers|missed pickup|missed the pickup|missed my pickup|pickup no show|pickup window passed|pickup window has passed|past the pickup window|past our pickup window|late for pickup|late to pick up|pickup delayed|delayed pickup|delay at pickup|pickup was cancelled|pickup was canceled|cancelled pickup|canceled pickup|cancelled my pickup|canceled my pickup|pickup cancelled|pickup canceled|no truck yet|where are my movers|waiting for the movers|waiting for movers|waiting for the truck|driver still isnt here|driver isnt here|the truck never came|movers never showed|movers havent arrived|movers have not arrived|movers arent here|movers did not show|moving company did not show|movers didnt come|movers never came|movers havent shown|movers have not come|movers didnt show up|truck didnt show up|no vinieron a recoger|no llegaron los de la mudanza|me dejaron plantada|me dejaron plantado|no se presento la empresa|no llegaron a recoger|no pasaron a recoger|no han venido a recoger|nadie vino a cargar|nadie vino a recoger|cancelo la recogida|cancelaron la recogida|recogida cancelada|recogida tarde|retraso la recogida|atraso la recogida|anticipo y no llegaron|anticipo y no vinieron|no llega el camion|no ha llegado el camion|no llego el camion|el camion no llego|camion no llega|esperando al camion|me cancelaron el traslado|no vinieron los de|mudanza no vino|mudanza no llego|los de la mudanza no llegaron|mudanza no se presento|los de la mudanza no vinieron|truck never came|no vinieron a buscar|nobody came|nobody has arrived|crew didnt come|missed pick up|missed the pick up|late for pick up|pickup never came|no pickup yet|late pick up|no llega la mudanza|no ha llegado la mudanza|no llegaron a cargar|moving van is late|movers did not arrive|movers didnt arrive|to pick up and never|not here for pickup|they didnt come to pick up|havent arrived for pickup|not coming for pickup|movers arent coming|the mover and he never came|past the window and the crew|no llegaron por mis cosas|anticipo y nunca llegaron|no vinieron por mis cosas|no llegaron por mis muebles|no recogieron mis cosas|el camion no ha llegado|camioneta no llego|no llego la camioneta|empresa de mudanzas no llego|la empresa no vino|no llegaron los mudanceros|never showed up|our mover never came|moving company never came|no ha venido la mudanza|mover didnt come|waiting for my movers|moving company never showed|moving company didnt come|mover hasnt shown up|no llega el equipo de mudanza|cancelaron mi recogida|late pickup|demoraron la recogida|plantaron los de la mudanza|cancelaron mi mudanza|nadie llego a recoger|todavia no llega el camion|movers never arrived|the mover never arrived|they never arrived for pickup|never arrived to pick up|the mover never came|moving company never arrived|mover didnt arrive|the truck never arrived|the truck hasnt arrived|the crew never arrived|no llegaron a la recogida|chofer no llego|no se presentaron a recoger|no one came|no one has arrived|ghosted me at pickup|didnt turn up|did not turn up|wont show up|never turned up|wont be coming|no one is here|no truck here|movers nowhere|truck has not arrived|company is late|company still isnt here|moving company cancelled|moving company canceled|nobody arrived|late moving company|no ha venido el camion|la empresa no llego|no llego la empresa|no llega el chofer|camion esta tarde|nunca vinieron a|no recogieron mis muebles|esperando al transportista|deposito y no llegaron|deposito y nunca llegaron|pague y no llegaron|pague y no vinieron|ya pague y no vienen|sin recoger mis cosas|no vinieron por los muebles|no se presentaron los|planton de la mudanza|el equipo aun no llega|no vino el camion",
    unless:
      "waste|garbage|trash|recycling|recycle|mattress pickup|basura|reciclaje|colchon usado|usps|delivery delay|delivery truck|for delivery|to deliver|at delivery|to unload|to drop off|demora en la entrega|a entregar|para la entrega|delivery is|mi mesa|mis paquetes|package|packages|my mail|rental truck|refund never arrived|never showed me|didnt show me|didnt show the|didnt show us|my delivery|late delivery|delivery is late|delivery was late|at dropoff|for dropoff|unload|unloaded|canceled the delivery|missed delivery|late fee|notificacion de entrega|entrega tarde|al entregar|para descargar|al descargar|no me entregan|didnt show a|didnt show their|didnt show his|didnt show any|didnt show her|old mattress|mattress collection|garden waste|old couch pickup|pick up garbage|did not show me|did not show us|didnt show identification|did not show identification|cancel my pickup|can i cancel|how to cancel|puedo cancelar|yard waste|trash bin|junk removal|old furniture pickup|for a late fee|can i reschedule|want to cancel|quiero cancelar|can i change my pickup|actualizar la recogida|for a package|truck rental|rented truck|delivery driver|delivery crew|to make a delivery|on delivery|for the delivery|didnt show you|didnt show paperwork|no one came to fix|no one came to inspect|did not turn up the|a descargar|para entregar|la entrega|reparto|entregaron|alquiler de camion|camion de alquiler|camion rentado|no one came to deliver|rent a truck|rental van|mailbox|wrong address|delivery rescheduled|final delivery|nobody came to look|no one came to look|to inspect|to give an estimate|for an estimate|to do a survey",
    groups: [
      [
        "mover movers pickup",
        "late overdue canceled cancelled delayed absent lateness ghosted vanished",
      ],
      ["truck crew", "late overdue delayed"],
      [
        "mudanza mudanceros mudanzas recogida chofer camion transportista",
        "tarde cancelaron cancelo retrasaron retraso atrasaron atraso demoraron demora retrasada retrasado atrasada atrasado demorada demorado",
      ],
    ],
    near: "movers mover mudanza mudanzas pickup",
  },
  {
    key: "sent",
    terms:
      "sent gave paid transferi disclosed shared wired charged debited deposited pague envie comparti di transferencia cobraron mande cobrado entered pagamos mandamos compartimos",
    pairs:
      "already paid|already sent|shared a code|gave a code|charged twice|unauthorized charge|card charge|cargo a mi tarjeta|pague dos veces|ya pague|envie dinero|sent money|pague ayer|gave them|shared my|gave my|ya di|ya envie|di mi codigo|pague por|envie el dinero|a card charge|card payment|cargo no autorizado|cobro no autorizado|charge i didnt make|ya transferi|cobro duplicado|unauthorized payment|unauthorized transfer|unauthorized card|sent my|i sent|we sent|i entered|gave out|shared the code|gave my code|le mande|comparti la clave|escribi mi|di la clave|di el codigo|les envie|me cobraron|pague un anticipo|paid twice",
  },
  {
    key: "held",
    terms:
      "hostage held withholding release holding extortion ransom stolen kept unload refusing refused disappeared retienen retiene secuestro rescate llevaron robo sueltan descargar entregan withhold taken kidnapped robbed retener quedarse retuvieron desaparecio desaparecieron amenazan cerraron rechazan robado",
    pairs:
      "took my|they took|wont unload|wont deliver|wont release|never showed|refuse to|holding my|no quieren descargar|no sueltan|se llevaron|no me entregan|wont give|wont hand|wont bring|refuses to|refusing to|holding everything|have my stuff|until i pay|stole my|keeping all|no me dan|no me devuelven|se quedan|se fueron con|retienen la carga|quedarse con|stuff back|pay to get|keep my things|wont return|my furniture back|tienen mis cosas|no me quieren dar|retienen mis cosas|holding my shipment|wont let me have|cannot get my|no entregan|cant get my|hold my things",
  },
  {
    key: "crew",
    paired: arriving,
    terms:
      "stranger imposter crew different outside suspicious showed unfamiliar impostor mismatch wrong unidentified desconocido aparecio llegaron distinta afuera diferente placas conductores",
    pairs:
      "showed up|different company|another truck|new crew|truck outside|otro camion|otra empresa|camion aqui|esta aqui|no conozco|otra furgoneta|truck does not match|truck doesnt match|wrong company|carrier changed|unfamiliar driver|no conocen|no los reconozco|no es de la empresa|no es de la compania|not my driver|wrong plate|plate number|number changed|name changed|driver changed|change of company|name on truck|name on the truck|truck name|nombre del camion",
  },
  {
    key: "higher",
    paired: loadChange,
    terms:
      "higher raised doubled total estimate extra increased price costs bill increase more changed raises subio mas cobro precio factura cambio rescission supplemental revised replace revision supplement signature blank presupuesto aumenta volumen cargaron cargando cargado cargar loaded added cubic shuttle costo stairs cubicos firma papel additional carry estimacion estimado revisada complementario hoja",
    pairs:
      unsigned +
      "|" +
      "extra charge|more money|price changed|went up|more cash|bill doubled|cobrar mas|mas dinero|cargo extra|aumento el precio|another fee|extra fee|additional charge|precio nuevo|nuevo precio|more than the quote|more than agreed|charged extra|raised price|new amount|piden el doble|cobrando el doble|cobran el doble|el doble|me cobran mas|pagar el doble|estimate after|added fees|stairs charge|ocupa mas espacio|la mitad en el camion|load already started|shipment got bigger|new quote after|cobran de mas|mas pies cubicos|extra cubic feet|revisaron lo que|cargo por un camion|cargo por otro camion",
  },
  {
    key: "pressure",
    paired: advance,
    terms:
      "pay cash venmo zelle bitcoin wire giftcard money pressure verification give demands demanding asking transfer wants password passcode pin piden exigen efectivo quieren codigo pagar dinero asked want request solicito mande clave giro",
    pairs:
      "gift card|verification code|pay now|right now|tarjeta de regalo|piden zelle|codigo de verificacion|gift cards|one time|urgent payment|code now|bank code now|wants my code|tarjetas de regalo|they need a code|payment request|pay a stranger|pay them|pay by|pay with|asking for a code|send a code|ask for a code|sent me|sent us|sent the code to me|he sent a code|she sent a code|they sent a code|me enviaron|quieren que mande|me mandaron|me piden la clave|enviarme un codigo|me mandan|les de la clave|asking me for|they ask for|they asked for|piden un giro|piden una transferencia",
  },
];

// A request about returning a mover payment need not involve a missing shipment.
export const paymentReturn = {
  terms: "chargeback contracargo",
  pairs:
    "booking deposit back|money back from the mover|deposit back from|return my deposit|wont refund my deposit|refund my deposit|refund from the mover|deposito de vuelta|devuelven el anticipo|devuelven mi dinero|devuelve el anticipo|devolver el anticipo|took my money|stole my money|se llevaron mi dinero|retienen mi dinero|quedaron con mi dinero|no devuelven el pago",
  groups: [
    [
      "deposit deposits downpayment",
      "refund return returned back keeping kept stole taken took withheld holding give",
    ],
    [
      "anticipo deposito adelanto",
      "devolucion devolver devuelven reembolso devuelva devolverme vuelta retienen quedaron quedo llevaron devolvieron",
    ],
  ],
};
// Separate absence and payment questions from stronger evidence about a specific risk.
export const truckRisks = [
  {
    key: "sent",
    terms: "disclosed",
    pairs:
      "i gave a code|gave my code|gave out a code|gave them my code|i gave them the code|i shared my code|i shared the code|shared a code|i wired|i already wired|i sent money|i already sent money|i paid by zelle|i paid using zelle|i paid with zelle|i gave them my pin|i shared a password|i shared a pin|comparti un codigo|comparti mi codigo|ya di mi codigo|les di el codigo|envie el codigo|mande el codigo|comparti la clave|ya envie dinero|ya pague con zelle|ya hice una transferencia|ya transferi|i sent a code|i already sent a code|i gave the code|i sent them my code|i gave them a code|i sent it|i transferred|i paid by wire|sent them money|i gave them my bank code|i gave them my verification code|i shared my bank code|we wired|shared my code|comparti el codigo|ya di el codigo|di el codigo|les mande el codigo|les envie dinero|les mande dinero|ya envie el dinero|me cobraron dos veces|gave them a one time code|gave them a bank code|i gave my verification code|i gave them the access code|i sent the code|i gave a verification code|shared the bank code|i shared a one time code|they took my money|i already paid by wire|ya mande dinero|comparti el codigo del banco|ya les pague por transferencia",
    groups: [
      ["gave sent disclosed shared entered", "pin password passcode"],
      ["comparti di", "contrasena clave"],
      ["sent gave shared disclosed entered", "passcodes passwords pins"],
    ],
  },
  {
    key: "held",
    terms: "hostage extortion secuestro",
    pairs:
      "wont unload|no quieren descargar|no me dan mis cosas|to release my shipment|to release my belongings|they have my stuff|and have my stuff|movers have my stuff|they have my things|and have my things|movers have my things|they have our things|and have our things|movers have our things|has my things|has our belongings|they have our belongings|and have our belongings|movers have our belongings|has my furniture|they have my furniture|and have my furniture|movers have my furniture|they took my boxes|they took our boxes|took my things|will not release|wont release|wont deliver|with my belongings|with my things|with our boxes|with my boxes|tienen mis cosas|tienen mis cajas|se llevaron mis|con mis cosas|con mis cajas|no me devuelven mis|they have my boxes|and have my boxes|movers have my boxes|they have our boxes|and have our boxes|movers have our boxes|they have the shipment|and have the shipment|movers have the shipment|they have my belongings|and have my belongings|movers have my belongings|retienen la carga|mis cajas y mi deposito|to release the truck|retienen mis cosas|refuse to deliver",
    groups: [
      [
        "took taken has holding withholding held refusing kept",
        "stuff furniture goods boxes belongings load shipment items truck",
      ],
      ["tienen retiene llevo llevaron retienen devuelven", "cosas cajas muebles carga camion"],
    ],
  },
  {
    key: "pressure",
    terms: "zelle venmo crypto bitcoin passcode password codigo clave contrasena pin",
    pairs:
      "bank code|verification code|a code|my code|one time code|pay now|gift card|money now|additional cash|wire transfer|need a transfer|for a transfer|another payment|another deposit|second deposit|pay again|new payee|different payee|pay to hold|pay by|money transfer|otra transferencia|otro anticipo|otro deposito|segundo deposito|pagar de nuevo|tarjeta de regalo|cuenta nueva|pagar otra vez|money wired|send another payment|a second payment|a second transfer|another transfer|demand payment|me cobran de nuevo|quieren una transferencia|otro pago|el doble de anticipo|payment request|pay another|wants me to wire|pay with|pay a second deposit|another advance|new deposit|piden un deposito|nueva cuenta|mas efectivo|darles un codigo",
    groups: [
      [
        "wants asking ask requested need demand demanding insist pressure pay want asked requests requesting demands",
        "money cash payment wire transfer code",
      ],
      [
        "pagar piden pide pidieron exigen envia quieren exige solicita",
        "dinero efectivo pago transferencia",
      ],
    ],
  },
  {
    key: "crew",
    terms: "substitute replacement imposter impostor desconocidos",
    pairs:
      "another crew|different crew|another company|different company|another truck|different truck|wrong truck|new truck|other driver|different driver|new driver|new crew|different carrier|carrier changed|otro camion|otro equipo|otra empresa|otro conductor|otro chofer|otro transportista|no conozco",
  },
  {
    key: "higher",
    terms: "doubled supplemental duplicaron",
    pairs:
      "price went up|price changed|more money|extra fee|extra charge|more than|another fee|change my quote|a higher estimate|blank form|mas dinero|subio el precio|cargo extra|otro precio|factura mayor",
  },
];

// Exact words only. Display the existing conditional instruction, never place a call.
export const danger =
  "danger|emergency|sos|im unsafe|feel unsafe|threats|threatened me|threatened us|threatening me|threatening us|im threatened|under threat|physical threat|threat to hurt|threat to my|threatening my|threatened my|threaten me|threatened our|threatening our|afraid for|scared|afraid|i fear|fear for|im not safe|dont feel safe|not safe here|in trouble now|need police|call 911|dial 911|call 9 1 1|help police|help me now|in danger|trapped|attacked|peligro|emergencia|auxilio|socorro|ayuda urgente|no estoy a salvo|miedo|temo por|me amenazan|me amenaza|nos amenaza|amenazas|me amenazaron|nos amenazaron|amenazando con golpear|amenazan con herir|atrapada|atrapado|encerrada|encerrado|encerraron|llamar al 911|llama al 911|necesito policia|atacaron|blocking my exit|blocking our exit|blocked my exit|blocked our exit|cant get out of the truck|locked me in|locked us in|stopped me from leaving|stopped us from leaving|locked inside the van|locked inside the truck|blocked the exit|bloquean la salida|bloquea la salida|bloqueando la salida|nos tienen encerrados|nos tienen encerradas|no puedo salir del camion|no puedo salir de la camioneta";

// Watch for a blocked exit at the end of a question or with an explicit
// place or condition. Leaving a review or a lease is a different question.
export const exitRisk =
  "wont let me leave|wont let us leave|will not let me leave|will not let us leave|wont let me out|wont let us out|not letting me leave|not letting us leave|not allowing me to leave|not allowing us to leave|no me dejan salir|no nos dejan salir|no me deja salir|no nos deja salir|me impiden salir|nos impiden salir|no me permiten salir|no nos permiten salir";
export const exitContext =
  "until|unless|before|and|or|without|here|the room|the truck|the van|the building|the house|the apartment|my home|my apartment|now|please|help|because|when|de la casa|del edificio|del camion|de la camioneta|del apartamento|del cuarto|de aqui|hasta|ni|aunque|sin|antes|ahora|y|porque|ayuda";

// Ordered direct headings within the renter guide. A moving vehicle or
// carrier can rule out a coincidental two-clue match (unless).
export const housing = [
  {
    key: "court",
    terms: "summons audiencia citatorio detainer juicio tribunal juzgado comparecencia",
    pairs:
      "unlawful detainer|eviction complaint|eviction hearing|eviction lawsuit|eviction case|show cause|writ of restitution|housing justice project|eviction defense|judicial de desalojo|citacion judicial|citacion de desalojo|demanda de desalojo|demanda por alquiler|court papers|eviction court|court date|orden de la corte|corte de vivienda|hearing tomorrow|papers from the court|documentos judiciales|papeles de la corte|audiencia en la corte|court order to leave|order of eviction|writ to evict|order to move out|notice of appearance|orden de restitucion|orden judicial de restitucion|orden de mostrar causa|orden de presentar causa|orden de demostrar causa|sheriffs eviction|sheriff eviction|writ for eviction|eviction storage|storage after eviction|storage after an eviction|storage during eviction|guardar mis cosas tras el desalojo|guardar mis cosas por desalojo|sheriff is evicting|sheriff is coming to evict|sheriff will evict|orden de presentar motivos|orden de justificar",
    groups: [
      [
        "eviction summons landlord evicted detainer ejectment desalojo desahucio arrendador propietario alquiler vivienda casa desocupar",
        "case complaint papers filed court hearing order lawyer suit judge demandan judicial citatorio citacion demanda audiencia orden juicio corte tribunal writ sheriff alguacil abogado abogada",
      ],
      [
        "sheriff alguacil",
        "posted door puerta apartamento apartment home locks belongings furniture cerradura cerraduras candados pertenencias",
      ],
      ["writ", "belongings storage property sheriff landlord served"],
      ["retencion", "ilicita"],
    ],
    unless:
      "truck|trucks|van|trailer|mover|movers|mudancero|transportista|camion|camiones|camioneta|furgoneta|vehiculo|moving company|moving firm|empresa de mudanzas|empresa de mudanza|sin orden judicial|sin una orden|sin orden de la corte|without a court order|without an order|without a judge|mudanza|mudanzas",
  },
  {
    key: "shelter",
    terms:
      "homeless unhoused unsheltered shelters shelter warming youthcare kcrha refugio refugios albergue albergues intemperie",
    pairs:
      "nowhere to go|nowhere to sleep|nowhere to stay|no place to go|no place to stay|no place to sleep|place to sleep tonight|need a bed tonight|place to stay tonight|sleeping in my car|sleeping outside|sleep outside|living outside|sleep in car|king county shelter|homeless tonight|marys place|sin techo|sin hogar|sin casa|donde quedarme|donde quedarnos|donde dormir|lugar para dormir|calentamiento|viviendo en el coche|duermo en el auto|a la intemperie|donde pasar la noche|sleeping in a truck|sleeping in the truck|sleeping in my truck|sleep in my truck",
    groups: [
      [
        "sleep sleeping slept live living staying durmiendo dormir dormimos dormi duermo vivo vivimos viviendo dormiremos",
        "outside street outdoors unsheltered sidewalk car van park vehicle auto camioneta carro coche vehiculo calle parque afuera intemperie",
      ],
    ],
  },
  {
    key: "listing",
    terms: "rentalfraud",
    pairs:
      "rental ad|apartment ad|rental listing|housing ad|fake landlord|fake apartment|is this rental real|fake rental|real landlord|rental scam|housing scam|before a tour|without seeing the apartment|gift cards for rent|estafa de renta|estafa de alquiler|anuncio de piso|anuncio de alquiler|anuncio de apartamento|anuncio de la casa|alquiler falso|arriendo falso|propietario falso|casa que no existe|estafaron con el alquiler|antes de ver el apartamento|sin ver el piso|before seeing the apartment|before seeing apartment|before i view|deposit before seeing|antes de ver la casa|sin ver la casa|sin ver el apartamento|deposit before i can see|deposit before you can see|before i can see the house",
    groups: [
      [
        "landlord listing housing lease rental apartment house property owner piso vivienda propiedad arriendo apartamento arrendador propietario casero alquiler casa renta anuncio habitacion",
        "fake scam scammer scammed fraud fraudulent craigslist copied impersonator wire zelle venmo crypto giftcard tour falsos falsa falso robo fraude estafa estafaron estafador sospechoso clonada clonado transferencia giro inexistente inventada",
      ],
      ["deposit deposito", "tour showing visita viewing"],
      [
        "landlord manager rental apartment house renta alquiler propietario dueno casero apartamento",
        "cards tarjetas",
      ],
    ],
    unless:
      "truck|trucks|van|trailer|mover|movers|mudancero|transportista|camion|camiones|camioneta|furgoneta|vehiculo|moving company|moving firm|empresa de mudanzas|empresa de mudanza",
  },
  {
    key: "building",
    terms:
      "trao demolition demolishing demolish demolished remodeling redevelopment rezoning renovations renovation demolicion remodelacion reurbanizacion derribar",
    pairs:
      "tenant packet|relocation packet|tenant relocation license|rent restrictions|income restrictions|tearing down|torn down|major rehab|change in use|change of use|major work|residential conversion|paquete de reubicacion|licencia de reubicacion|demoler el edificio|obras mayores|eliminacion de limites|restriccion de renta|cambio de uso|obras en el edificio|building will change|cambios en el edificio",
    groups: [
      [
        "building apartment landlord property unit rental complex house home tenants edificio piso apartamento vivienda casa inquilinos",
        "demolish razed demolished converting converted conversion construction remodel renovate renovations redevelopment rehab project rebuilt replaced remodelacion renovacion remodelar demoler obras obra reparaciones derribar renovar demolicion",
      ],
    ],
  },
  {
    key: "increase",
    terms: "edra",
    pairs:
      "rent hike|rent increase|rent cost increase|higher rent|housing cost increase|increase in rent|raising my rent|economic displacement|increase in housing|raise the rent|monthly rent is higher|aumento de alquiler|aumento del alquiler|subida de alquiler|subida del alquiler|aumento de renta|aumento de vivienda|aumento de la renta|costo de la vivienda subio|desplazamiento economico|rent went up|rent going up|rent goes up|rent is up|rent was raised",
    groups: [
      [
        "rent housing landlord tenant alquiler renta vivienda arriendo alquileres rentas arrendador propietario",
        "increase raises raising increased increases hike hikes hiking doubled jumped rising risen rise costlier pricier higher raise suba aumento aumentos subio subir subieron suben caro cara aumenta aumentar aumentan duplicaron incremento incrementos subida raised",
      ],
    ],
    unless:
      "truck|trucks|van|trailer|mover|movers|mudancero|transportista|camion|camiones|camioneta|furgoneta|vehiculo|moving company|moving firm|empresa de mudanzas|empresa de mudanza",
  },
  {
    key: "arrears",
    terms: "arrears kkch renthelp",
    pairs:
      "pay my rent|pay the rent|help paying rent|behind on rent|behind on my rent|pay rent|past due rent|rent money|back rent|keep king county housed|rent relief|rent assistance|rental assistance|rent debt|united way|rental aid|unpaid rent|unable to pay the rent|renta atrasada|debo renta|ayuda para la renta|pagar la renta|pago la renta|pagar mi alquiler|pagar el alquiler|renta pendiente|alquiler atrasado|renta vencida|pagar el arriendo|atrasos de renta|afford rent|afford my rent|afford the rent",
    groups: [
      [
        "rent landlord renter housing renta alquiler casero arrendador propietario arriendo",
        "arrears past overdue late behind debt owe owed owes outstanding owing unpaid struggling short cannot due atrasado atrasada vencida atrasos atras atrasados atrasadas atrase debiendo pendiente debo pague deuda deudas morosidad atrasar",
      ],
    ],
  },
  {
    key: "deposit",
    paired: [
      [
        "deposit|security deposit|deposito|fianza|mitad por adelantado",
        "landlord|leasing office|rent|for the apartment|before i can move in|casero|casera|dueno|duena|para alquilar|por el apartamento|al alquilar|el apartamento",
        "damage|refund|back|cleaning|deductions|inspect|statement|inventory|walkthrough|inspection|devolver|descuentos|reembolso|inventario|limpieza|eviction|evicted|evicting|desalojar|desalojarme|aviso|notice|lockout|court|homeless|mover|movers|truck|camion|mudancero|empresa de mudanzas",
      ],
    ],
    terms: "mensualidades fraccionar",
    pairs:
      "move in costs|move in charges|move in fees|upfront costs|move in deposit|last months rent|last month rent|first and last|apartment deposit|deposit payment|split deposit|split my deposit|pay in parts|pet deposit|deposito por mascota|deposito de mascota|gastos de entrada|cargos de entrada|ultimo mes|pagar en partes|por partes el deposito|pagos a plazos|pago a plazos|gastos de ingreso|move in payments|rental payment plan|deposit to hold an apartment|deposit to hold the apartment|holding fee for a rental home|holding fee for an apartment|holding fee for the apartment|holding deposit|hold the apartment|hold an apartment|reservar el apartamento|reservar la vivienda|cargo de reserva",
    groups: [
      [
        "deposit deposits deposito entrada garantia",
        "split spread installments installment monthly upfront afford payments partial last partes cuotas mensual mensuales poco plazos abonos adelantado nueva nuevo adelantada mascotas parts months reservar retener",
      ],
      [
        "instalments installments installment instalment plans payments monthly cuotas abonos plazos",
        "landlord rent apartment rental lease house security movein housing deposit renta vivienda alquiler deposito propietario arriendo casero",
      ],
      [
        "apartment house home lease landlord vivienda alquiler apartamento departamento arrendador",
        "reservation reservar reserva",
      ],
    ],
    unless:
      "truck|trucks|van|trailer|mover|movers|mudancero|transportista|camion|camiones|camioneta|furgoneta|vehiculo|moving company|moving firm|empresa de mudanzas|empresa de mudanza",
  },
  {
    key: "notice",
    terms:
      "eviction evict evicting evicted evictions vacate desahucio desalojo desocupar desalojar desalojarme desalojarnos desalojan desalojando echan desahucian",
    pairs:
      "lockout notice|notice of lockout|notice to move|notice to quit|notice to leave|notice to end|ending my tenancy|end of tenancy|pay or leave|termination notice|they want me out|notice to terminate|landlord notice|landlord gave me|notice from my landlord|forcing me to leave|told to leave|pague o desocupe|pagar o salir|quieren sacar|quieren que me vaya|quiere que me vaya|sacarme de la casa|me van a sacar|terminacion del alquiler|aviso del propietario|wants us out|want us out|wants me out|kicking me out|kicking us out|eviction notice|kick me out|landlord wont let me|landlord wont let us|tenant lock out|tenant lockout|landlord locked|locked out by my landlord|locked out by the property manager|landlord turned off|landlord shut off|landlord switched off|landlord disconnected|locked out of our apartment|locked out of my apartment|no me deja entrar|no nos deja entrar|no puedo entrar a mi apartamento|cerraron mi apartamento|no me dejan entrar|landlord changed the locks|landlord changed my locks|landlord changed our locks|landlord changed locks|landlord changing the locks|landlord has changed the locks|landlord is changing locks|landlord replaced the locks|property manager changed my locks",
    groups: [
      [
        "landlord tenancy tenant apartment lease rental owner vivienda casa alquiler dueno propietario arrendador casero arriendo renta departamento apartamento arrendamiento",
        "notice forced forcing vacate eviction termination terminating quit kicked aviso notificacion carta desocupe desalojar echar irme vaya terminacion salir sacan obligan",
      ],
      [
        "landlord tenant casero arrendador propietario dueno",
        "locked lockout disconnected cortaron corto bloqueo bloquearon",
      ],
      ["tenant", "locks"],
      ["landlord", "cutoff shut"],
      ["cerradura cerraduras candados candado", "cambiaron cambio quitaron bloquearon"],
      ["apartment tenant", "locked"],
    ],
  },
];
