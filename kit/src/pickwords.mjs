// Local vocabulary for the two editors. Every count starts at zero.
// The third field names a PackedSize band in the native editor only.
// A fourth field proposes a fragile mark for the resident to review.
export const names = {
  sofa: ["Sofa", "Sofá", "sofa"],
  chair: ["Chair", "Silla", "chair"],
  armchair: ["Armchair", "Sillón", "large"],
  coffeeTable: ["Coffee table", "Mesa de centro", "table"],
  shelf: ["Bookcase", "Librero", "large"],
  tv: ["TV", "Televisor", "large", true],
  lamp: ["Lamp", "Lámpara", "medium", true],
  rug: ["Rug", "Alfombra", "large"],
  book: ["Book", "Libro", "book"],
  table: ["Table", "Mesa", "table"],
  stool: ["Stool", "Taburete", "chair"],
  plate: ["Plate", "Plato", "dish", true],
  mug: ["Mug", "Taza", "dish", true],
  glass: ["Drinking glass", "Vaso de vidrio", "dish", true],
  bowl: ["Bowl", "Tazón", "dish", true],
  pot: ["Pot", "Olla", "medium"],
  toaster: ["Toaster", "Tostadora", "medium"],
  coffeeMaker: ["Coffee maker", "Cafetera", "medium", true],
  bench: ["Bench", "Banco", "large"],
  sideboard: ["Sideboard", "Aparador", "large"],
  art: ["Framed picture", "Cuadro", "medium", true],
  bed: ["Bed", "Cama", "bed"],
  nightstand: ["Nightstand", "Mesa de noche", "large"],
  dresser: ["Dresser", "Cómoda", "large"],
  clothing: ["Garment", "Prenda de ropa", "clothing"],
  mirror: ["Mirror", "Espejo", "large", true],
  pillow: ["Pillow", "Almohada", "medium"],
  linen: ["Blanket", "Manta", "medium"],
  bag: ["Suitcase", "Maleta", "large"],
  towel: ["Towel", "Toalla", "clothing"],
  mat: ["Bath mat", "Tapete de baño", "small"],
  basket: ["Laundry basket", "Cesto de ropa", "medium"],
  rack: ["Freestanding shelf", "Estante independiente", "large"],
  scale: ["Bathroom scale", "Báscula de baño", "medium"],
  desk: ["Desk", "Escritorio", "table"],
  monitor: ["Monitor", "Pantalla de computadora", "medium", true],
  cabinet: ["File cabinet", "Archivador", "large"],
  printer: ["Printer", "Impresora", "medium", true],
  keyboard: ["Keyboard", "Teclado", "small"],
  bike: ["Bicycle", "Bicicleta", "large"],
  tools: ["Toolbox", "Caja de herramientas", "medium"],
  ladder: ["Ladder", "Escalera de mano", "large"],
  workbench: ["Workbench", "Mesa de trabajo", "table"],
  stroller: ["Stroller", "Cochecito de bebé", "large"],
  vacuum: ["Vacuum cleaner", "Aspiradora", "medium"],
  folded: ["Folding chair", "Silla plegable", "chair"],
  patioTable: ["Patio table", "Mesa de patio", "table"],
  planter: ["Empty planter", "Maceta vacía", "medium", true],
  umbrella: ["Patio umbrella", "Sombrilla de patio", "large"],
  carton: ["Moving box", "Caja de mudanza", "carton"],
};
// Default room names are editable in the guide. On iPhone a set of
// suggestions can change without moving the user to a different room.
export const rooms = {
  living: [
    "Living room",
    "Sala",
    ["sofa", "armchair", "coffeeTable", "tv", "lamp", "shelf", "book", "rug", "chair"],
  ],
  kitchen: [
    "Kitchen",
    "Cocina",
    ["plate", "mug", "glass", "bowl", "pot", "toaster", "coffeeMaker", "stool", "table", "chair"],
  ],
  dining: [
    "Dining room",
    "Comedor",
    ["table", "chair", "bench", "sideboard", "plate", "glass", "bowl", "art", "rug"],
  ],
  bedroom: [
    "Bedroom",
    "Dormitorio",
    ["bed", "nightstand", "dresser", "lamp", "clothing", "pillow", "linen", "mirror", "bag"],
  ],
  bathroom: ["Bathroom", "Baño", ["towel", "mat", "mirror", "basket", "rack", "scale"]],
  office: [
    "Office",
    "Oficina",
    ["desk", "chair", "monitor", "keyboard", "printer", "lamp", "shelf", "book", "cabinet"],
  ],
  garage: [
    "Garage",
    "Garaje",
    ["bike", "tools", "ladder", "workbench", "rack", "stroller", "vacuum", "folded"],
  ],
  storage: [
    "Storage",
    "Trastero",
    ["rack", "bag", "tools", "vacuum", "bike", "stroller", "folded", "book"],
  ],
  outdoor: [
    "Outdoor space",
    "Exterior",
    ["patioTable", "chair", "folded", "bench", "planter", "umbrella", "bike"],
  ],
  other: [
    "Other room",
    "Otra habitación",
    ["chair", "table", "lamp", "rack", "art", "book", "bag", "rug"],
  ],
};
export const isKind = (kind) => Object.hasOwn(rooms, kind);
export function options(kind) {
  if (!isKind(kind)) throw new Error("Choose a room for suggestions.");
  return [...rooms[kind][2], "carton"];
}
export function name(id, lang) {
  if (!Object.hasOwn(names, id)) throw new Error("Choose an item from this room.");
  return names[id][lang === "es" ? 1 : 0];
}
export function room(kind, lang) {
  if (!isKind(kind)) throw new Error("Choose a room for suggestions.");
  return rooms[kind][lang === "es" ? 1 : 0];
}
const words = new Map(
  Object.entries(names).flatMap(([id, pair]) => pair.slice(0, 2).map((v) => [v.toLowerCase(), id])),
);
export function alias(key) {
  return words.get(key);
}
