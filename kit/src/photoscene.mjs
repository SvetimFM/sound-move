import * as U from "./ui.mjs";

// A fixed still life for practicing without granting access to a real picture.
// Reuse the same drawing in the introduction and on the marking surface.
function chair(transform) {
  return U.html`<g transform="${transform}" stroke="#193f38" stroke-linecap="round" stroke-linejoin="round">
    <g fill="#28564b" stroke-width="3">
      <path d="M32 116L27 209Q26 216 20 215L16 214 17 111 M122 110l13 89q1 6-5 6h-4l-18-91"/>
      <path d="M11 142L1 236q-1 5 4 5l5-1 15-95M104 145l7 87q4 5 11 0l-3-91"/>
      <path d="M6 198l112-4v8l-112 5z"/>
      <path d="M16 141 0 28q-1-8 8-9l7 1 13 115m45-10L63 6q0-6 7-6l6 2 10 121"/>
      <path d="M33 129 22 32l8-3 12 98M54 128 43 22l7-3 13 107"/>
    </g>
    <path d="M0 22Q28-5 73 2l4 25Q34 19 4 49Z" fill="#36725f" stroke-width="3"/>
    <path d="M5 25Q28 4 67 6" fill="none" stroke="#8cb18b" stroke-width="3"/>
    <path d="M8 135q-6 6 0 14l94 9q6 1 11-2l39-25v-10z" fill="#193f38"/>
    <path d="M12 133q-7 4-6 7l95 10q6 1 12-3l38-22q5-5-3-6L63 109z" fill="#609079" stroke-width="3"/>
    <path d="M12 139l86 9q5 1 10-1" fill="none" stroke="#a1b597" stroke-width="3"/>
    <path d="M21 51l9 69 M73 33l5 62 M13 161l-5 28 M110 163l2 20" fill="none" stroke="#538370" stroke-width="3"/>
  </g>`;
}

export function picture(description) {
  return U.html`<svg xmlns="http://www.w3.org/2000/svg" class="photo-example" width="720" height="430" viewBox="0 0 720 430" role="img" aria-label="${description}" focusable="false">
  <path fill="#f6eacf" d="M0 0h720v430H0z"/>
  <path fill="#e4d5b2" d="M0 0h54v232L0 280z"/>
  <path fill="#eacfa8" d="M0 257h720v173H0z"/>
  <path fill="#c99f73" d="M0 253h720v9H0z"/>
  <path fill="#d6b388" d="M0 219h720v36H0z"/>
  <path fill="#faefd4" d="M0 221h720v22H0z"/>
  <path fill="#fce7ad" d="M144 245h401l175 83v99H342z"/>
  <g stroke="#b5855c" fill="none" opacity=".48" stroke-width="2">
    <path d="M12 259-82 420M86 259 14 430M166 259l-59 171M239 260l-38 170M321 259l-16 171M394 259l25 171M464 259l54 171M542 260l76 170M630 260l84 170M696 260l80 142"/>
    <path d="M0 329h57m63 58h92m104-79h87m183 71h106m-258 14h71"/>
  </g>
  <path d="M171 0h370v179H171z" fill="#d3c0a0"/>
  <path d="M182 0h345v161H182z" fill="#b6d9d1"/>
  <path d="M182 98l37-26 29 3 61-28 22 7 59-39 23 13 19 19 20 4 75 44v66H182z" fill="#78a9a1"/>
  <path d="M316 66l74-51 23 13 19 19 20 4 22 14-40-3 7 13-35-20-14-18-12 14-9-4-25 17 7-13Z" fill="#fff8de"/>
  <path d="M182 83q70-2 113 17t122-6l110-17v58H182z" fill="#557f71"/>
  <path d="M182 104h345v57H182z" fill="#80b9b0"/>
  <path d="M199 117h33m-28 12h58m66-13h64m-42 15h21m25-15h27m47 27h49" fill="none" stroke="#d4e6ce" stroke-width="3"/>
  <path d="M409 134h65l-7 7h-50l-8-7M421 124h37l8 8h-51zm5-6h10v6h-10" fill="#fff6d6"/>
  <path d="M211 39q5-2 10 4 4-8 12-9m-5 22q6-2 9 3 5-6 10-5" fill="none" stroke="#355d51" stroke-width="2.5"/>
  <path d="M185 160v-17l18-48-6 4 8-22-10 6 15-36 14 37-10-9 10 30-8-4 14 40 10-31-9 5 14-34 14 35-8-6 15 42 20 8zM499 160l10-38-8 6 10-35-9 8 13-45 12 30v74z" fill="#325e52"/>
  <path d="M163 0h13v167h-13zm365 0h13v167h-13zM275 0h10v159h-10zm135 0h10v159h-10zM175 74h355v10H175z" fill="#fff7de"/>
  <path d="M178 0h6v162h-6zm107 0h4v160h-4zm135 0h4v160h-4zM177 84h350v5H177z" opacity=".36" fill="#5e796b"/>
  <path d="M153 156h397v15H153z" fill="#fff8e3"/>
  <path d="M153 170h397v5H153z" fill="#af8c69"/>
  <path d="M638 0h82v215h-9l-64-125z" fill="#e9dab9"/>
  <path d="M146 0h-30v210h12V11z" fill="#f2e2bf"/>
  <g fill="#875e47" opacity=".23">
    <ellipse cx="367" cy="348" rx="240" ry="35"/><ellipse cx="159" cy="365" rx="130" ry="24"/>
    <ellipse cx="519" cy="339" rx="103" ry="24"/><path d="M506 352l151-6 46 53-157 13-67-30z"/>
  </g>
  ${chair("translate(602,108) scale(-.97 .97)")}
  <g stroke="#603c2a" stroke-linejoin="round" stroke-width="3">
    <path d="M252 218l4 91 12 2 1-94M391 219l3 96 12 1 4-94" fill="#694531"/>
    <path d="M202 247l-10 109 15 2 17-111M446 243l12 110 15-2-6-111" fill="#a95b31"/>
    <path d="M208 264l-8 82m256-87 8 81" stroke="#da9355"/>
    <path d="M173 206h319v21c-10 67-307 67-319 0z" fill="#99512b"/>
    <ellipse cx="332.5" cy="208" rx="159.5" ry="45" fill="#cf8050"/>
    <g stroke="#a05832" stroke-width="2" fill="none" opacity=".65">
      <path d="M206 189q79 11 167-1t82 1M251 179q55 5 88-3M216 218q42-7 112-6t109-9m-171 33q69-1 113-13t91-4M388 230q23-5 38-6"/>
      <ellipse cx="264" cy="201" rx="20" ry="3"/>
    </g>
    <path d="M184 221c51 39 257 36 295 0" stroke="#ffcf84" stroke-width="4" fill="none"/>
  </g>
  ${chair("translate(48,134) scale(1.03 1.03)")}
  <g stroke="#77441e" stroke-width="3" stroke-linejoin="round">
    <path d="M524 297l116-14 42 26-119 19z" fill="#f1c375"/>
    <path d="M524 297l39 31v78l-39-30z" fill="#b66c31"/>
    <path d="M563 328l119-19v80l-119 17z" fill="#df9745"/>
    <path d="M543 312l117-16" fill="none" stroke-width="2"/>
    <path d="M575 291l41 29v23l18-3v-23l-40-28" fill="#ffe1a0" stroke-width="1.5"/>
    <path d="M581 362l36-5v24l-36 5z" fill="#fff0cb" stroke-width="1.4"/>
    <path d="M589 369l21-3m-21 10 12-2m45-2v-17m-6 7 6-7 6 5m11 10v-17m-6 7 6-7 6 5m-30 21 32-5" fill="none"/>
  </g>
</svg>`;
}
