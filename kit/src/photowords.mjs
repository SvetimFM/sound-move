const words = {
  title: ["Count in a photo", "Contar en una foto"],
  practice: ["Try the drawing", "Practicar con el dibujo"],
  room: ["Adding to", "Habitación"],
  exit: ["Back to room", "Volver a la habitación"],
  close: ["Close photo counting", "Cerrar el recuento con foto"],
  help: ["Moving day help", "Ayuda el día de la mudanza"],
  choose: ["Choose a photo", "Elegir una foto"],
  chooseOther: ["Start over", "Volver a empezar"],
  manual: [
    "You count each piece. Choose a photo on this device or practice below. You can always go back and type the counts.",
    "Tú cuentas cada objeto. Elige una foto del dispositivo o practica con el dibujo. También puedes volver y anotar las cantidades.",
  ],
  privacy: [
    "Homer displays the picture here without saving or sending it. Hiding this tab, printing or closing clears the picture and its unconfirmed counts.",
    "Homer muestra la foto aquí sin guardarla ni enviarla. Al ocultar la pestaña, imprimir o cerrar se borran la foto y las cantidades sin confirmar.",
  ],
  formats: [
    "Use a downloaded JPEG or PNG up to 20 MB and 24 megapixels. Avoid faces, documents and addresses.",
    "Usa un archivo JPEG o PNG descargado de hasta 20 MB y 24 megapíxeles. Evita caras, documentos y direcciones.",
  ],
  illustration: [
    "A chair on the left, a round table in the middle, another chair on the right and a sealed moving box in front.",
    "Una silla a la izquierda, una mesa redonda en el centro, otra silla a la derecha y una caja de mudanza cerrada al frente.",
  ],
  pictureAlt: [
    "Your temporary picture. Choose a name and use Add one for each piece.",
    "Tu foto temporal. Elige un nombre y usa Añadir uno por cada objeto.",
  ],
  example: ["Practice only · No changes to your room", "Solo práctica · No cambia tu habitación"],
  exercise: [
    "Try counting two chairs, one table and one box.",
    "Prueba con dos sillas, una mesa y una caja.",
  ],
  item: ["What are you counting?", "¿Qué estás contando?"],
  options: ["For this room", "Para esta habitación"],
  more: ["Other names", "Otros nombres"],
  instruction: [
    "Pick a name, then tap each piece or press Add one. Count a box or its contents once.",
    "Elige un nombre y toca cada objeto o pulsa Añadir uno. Cuenta la caja o su contenido una sola vez.",
  ],
  add: ["Add one", "Añadir uno"],
  undo: ["Undo last", "Deshacer último"],
  added: ["Added", "Se añadió"],
  removed: ["Removed", "Se quitó"],
  total: ["Counted here", "En este recuento"],
  count: ["Your count", "Tu recuento"],
  remove: ["Remove", "Quitar"],
  noPoint: ["Added with the button", "Se añadió con el botón"],
  marked: ["Marked on the picture", "Se marcó en la foto"],
  check: ["Check counts", "Revisar cantidades"],
  previous: ["Already here", "Ya anotados"],
  plus: ["Counted now", "Nuevos"],
  after: ["New total", "Nuevo total"],
  compare: ["Check for repeats", "Revisa si hay duplicados"],
  warning: [
    "Check that you haven’t already counted these pieces by hand, in another photo or in a box. Go back to remove any repeats.",
    "Comprueba si ya contaste estos objetos a mano, en otra foto o dentro de una caja. Vuelve para quitar los duplicados.",
  ],
  box: ["Each moving box gets a separate line.", "Cada caja de mudanza tendrá su propia fila."],
  use: ["Use these counts", "Usar estas cantidades"],
  addedToDraft: ["Added to this draft", "Se añadieron al borrador"],
  pending: [
    "Check the room, then choose Review list to finish.",
    "Revisa la habitación y elige Review list para terminar.",
  ],
  target: [
    "Only the counts go into this room draft. You’ll check the whole list before saving.",
    "Solo se añaden las cantidades al borrador. Podrás revisar la lista completa antes de guardar.",
  ],
  back: ["Keep counting", "Seguir contando"],
  goal: [
    "The drawing shows two chairs, one table and one box. These practice counts cannot change your room.",
    "El dibujo muestra dos sillas, una mesa y una caja. La práctica no cambia las cantidades de tu habitación.",
  ],
  correct: ["All four pieces match.", "Las cantidades de los cuatro objetos coinciden."],
  again: ["Check the drawing again.", "Vuelve a comparar las cantidades con el dibujo."],
  discard: [
    "Discard these photo marks? Your earlier room counts will stay.",
    "¿Quieres descartar las marcas de esta foto? Se conservan las cantidades anteriores de la habitación.",
  ],
  reading: ["Opening your photo…", "Abriendo la foto…"],
  ready: ["Ready to count.", "Puedes empezar a contar."],
  near: [
    "There’s a mark nearby. For a different piece beside it, use Add one.",
    "Ya hay una marca cerca. Para contar otro objeto al lado, usa Añadir uno.",
  ],
  outside: [
    "Choose a spot inside the picture or use Add one.",
    "Elige un punto dentro de la imagen o usa Añadir uno.",
  ],
  limit: [
    "Check these pieces first. You can mark up to 60 at a time.",
    "Revisa estos objetos primero. Puedes marcar hasta 60 en cada recuento.",
  ],
  empty: ["Count at least one piece first.", "Cuenta al menos un objeto primero."],
  rows: [
    "This list would have more than 300 lines. Remove some marks or finish the current list first.",
    "La lista tendría más de 300 filas. Quita algunas marcas o termina primero la lista actual.",
  ],
  quantity: [
    "A total is outside 1 to 500. Remove a mark or go back and check your earlier counts.",
    "Hay una cantidad fuera del límite de 1 a 500. Quita una marca o vuelve y revisa las cantidades anteriores.",
  ],
  stale: [
    "The room changed. Close this photo and check your earlier counts.",
    "Cambió la habitación. Cierra la foto y revisa las cantidades anteriores.",
  ],
  picture: [
    "This photo couldn’t open. Try a smaller downloaded JPEG or PNG copy, or go back and type the counts.",
    "No se pudo abrir la foto. Prueba con una copia JPEG o PNG más pequeña ya descargada, o vuelve y anota las cantidades.",
  ],
  unsupported: [
    "This browser can’t open a local photo here. Try the drawing or go back and type the counts.",
    "Este navegador no puede abrir una foto aquí. Prueba con el dibujo o vuelve y anota las cantidades.",
  ],
  hidden: [
    "Photo counting closed. Your earlier counts are still here.",
    "Se cerró el recuento con foto. Se conservan las cantidades anteriores.",
  ],
};

export function text(lang) {
  return Object.fromEntries(
    Object.entries(words).map(([id, pair]) => [id, pair[lang === "es" ? 1 : 0]]),
  );
}
