import * as E from "../src/engine.mjs";
import { familyMove } from "./family.mjs";
import { apply } from "./helpers.mjs";

export const fields = {
  method: "professional",
  priority: "convenience",
  packing: "shared",
  canDrive: "no",
  vehicle: "",
  placement: "yes",
  hiredLoading: "yes",
  firmDays: "yes",
  budget: "2,796.49",
};

export function decided() {
  const b = apply(E.parseBook(familyMove()), "ways", fields);
  return E.update(b, (n) => {
    n.done.push("plan-pack", "plan-load");
  });
}
