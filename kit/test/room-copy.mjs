import * as E from "../src/engine.mjs";
import * as Roster from "../src/roster.mjs";
import { dataFor } from "./helpers.mjs";

// The fixture contains no source words from the skipped line. Use the
// same form and one-use approval as the offline guide. Replace only the
// browser's clock and random IDs so the import can be checked in Swift.
export function roomCopy() {
  let b = E.blank();
  b.profile.fromCity = "Seattle";
  b.profile.fromState = "WA";
  b.profile.toCity = "Tacoma";
  b.profile.toState = "WA";
  const lines = [
    "Artículo,Tipo,Destino,Habitación,Cantidad,Frágil",
    "Silla,Objeto,Llevar,Comedor,5,No",
    "Lámpara,Objeto,Llevar,Salón,1,Sí",
    "Lámpara,Objeto,Llevar,SALÓN,1,No",
    "Cama,Objeto,Donar,Dormitorio,1,No",
    '"Platos, tazas",Caja,Llevar,Cocina,1,Sí',
    "Casa de muñecas,Objeto,Guardar,Estudio,3,No",
    "Excluir esto,Objeto,Vender,Estudio,1,No",
  ].join("\r\n");
  let d = Roster.start(b, dataFor({ lines }));
  d = Roster.toggle(d, 8);
  d = Roster.revise(
    d,
    2,
    dataFor({ room: "Comedor", label: "Silla", qty: 6, type: "item", disposition: "move" }),
  );
  const view = Roster.page(b, d);
  const approval = dataFor({ checkedList: true, keepDuplicates: true });
  if (!Roster.approval(view, approval)) throw new Error("List not ready");
  b = E.update(b, (n) => view.apply(n, approval));
  const ids = new Map(
    b.items.map((i, n) => [i.id, `0247bfbf-b82a-46ee-a0d6-${String(n + 1).padStart(12, "0")}`]),
  );
  const raw = JSON.stringify(JSON.parse(E.serialize(b)), (k, v) =>
    k === "occurredAt" ? "2028-02-03T16:00:00.000Z" : (ids.get(v) ?? v),
  );
  return E.serialize(E.parseBook(raw));
}
