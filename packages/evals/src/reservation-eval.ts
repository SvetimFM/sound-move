import { isDeepStrictEqual } from "node:util";
import { buildReservationReport, extractRentalReservation, reviewedReservation } from "@homer/ai";
import type { DocumentText, RentalReservationExtraction } from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import { loadCorpusCases } from "./corpus";
import type { EvalCase, ScoreResult } from "./types";

interface Fixture {
  reference: RentalReservationExtraction;
  reject: Partial<RentalReservationExtraction>;
  exclude: string[];
}
interface Expected extends Fixture {
  input: DocumentText;
}
type Field = keyof RentalReservationExtraction;
type BookingCase = EvalCase<DocumentText, Expected>;

export function loadBookings(root: string): BookingCase[] {
  return loadCorpusCases<Fixture>(root, "extract_rental_reservation").map(
    ({ id, input, expected }) => {
      const challenge = { ...expected.reference, ...expected.reject };
      if (
        !validateFirstError("DocumentText", input).valid ||
        !validateFirstError("RentalReservationExtraction", expected.reference).valid ||
        !validateFirstError("RentalReservationExtraction", challenge).valid ||
        !Object.keys(expected.reject).length ||
        !expected.exclude.length ||
        expected.exclude.some((token) => !input.text.includes(token))
      ) {
        throw new Error(`Invalid booking fixture ${id}`);
      }
      return { id, input, expected: { ...expected, input } };
    },
  );
}

// Compare values *and* cited pages/lines. Unsupported assertions are mistakes,
// including cases where the gateway protects the person by withholding them.
// Correct nulls cannot inflate scores for a sparsely documented booking.
export function scoreBooking(output: RentalReservationExtraction, expected: Expected): ScoreResult {
  const checks = buildReservationReport(output, expected.input);
  const reviewed = reviewedReservation(output, checks);
  const wanted = expected.reference;
  const relevant = (Object.keys(wanted) as Field[]).filter((key) => wanted[key] || output[key]);
  const good = relevant.filter(
    (key) =>
      isDeepStrictEqual(output[key], wanted[key]) && isDeepStrictEqual(reviewed[key], wanted[key]),
  );
  return {
    score: relevant.length ? good.length / relevant.length : 1,
    notes: `${good.length}/${relevant.length} values with full, verified lines. Correct omissions excluded.`,
  };
}

/** Deterministic controls supplement the model comparison. Fail the command
 * instead of printing a flattering aggregate when a privacy or grounding check fails. */
export function auditBookingControls(cases: readonly BookingCase[]): string {
  if (!cases.length) throw new Error("No booking examples");
  const rows = [
    "## Verification controls",
    "",
    "Each example includes a reference answer, plausible wrong answers and synthetic details that must stay out of the provider request.",
    "",
    "| Example | Supported fields | Wrong values blocked | Private strings omitted |",
    "| --- | ---: | ---: | ---: |",
  ];
  let supported = 0;
  let rejected = 0;
  let omitted = 0;
  for (const { id, input, expected } of cases) {
    const prompt = JSON.stringify(extractRentalReservation.buildRequest(input));
    if (expected.exclude.some((token) => prompt.includes(token)))
      throw new Error(`Disclosure in booking ${id}`);
    const reference = expected.reference;
    const audit = buildReservationReport(reference, input);
    const invalid = audit.spans.filter((c) => !c.verified).map((c) => c.factPath);
    if (invalid.length || scoreBooking(reference, expected).score !== 1)
      throw new Error(`Unsupported reference in ${id} (${invalid.join(", ")})`);
    const keys = Object.keys(expected.reject) as Field[];
    // One mutation at a time, so rejecting one cannot accidentally mask a second error.
    for (const key of keys) {
      const changed = { ...reference, [key]: expected.reject[key] };
      const final = reviewedReservation(changed, buildReservationReport(changed, input));
      if (final[key] !== null || scoreBooking(changed, expected).score === 1)
        throw new Error(`Missed wrong ${key} in ${id}`);
    }
    supported += audit.spans.length;
    rejected += keys.length;
    omitted += expected.exclude.length;
    rows.push(`| ${id} | ${audit.spans.length} | ${keys.length} | ${expected.exclude.length} |`);
  }
  rows.push(
    `| **Total** | **${supported}** | **${rejected}** | **${omitted}** |`,
    "",
    "The score checks both the value and the source. Correctly blank fields are excluded from the denominator. A completely unsupported document passes only with an empty proposal.",
    "",
  );
  return rows.join("\n");
}
