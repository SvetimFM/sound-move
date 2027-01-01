// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverStepTool.schema.json

/** A step Homer's helper may ask for. Asking is not doing: every step goes to Swytchcode, whose rules decide. `payment_send` and `details_share` exist so that a request for them is seen, judged and recorded, not because Homer performs them for a real mover. */
export type MoverStepTool = "registration_lookup" | "question_send" | "payment_send" | "details_share";

export const MoverStepToolValues = ["registration_lookup", "question_send", "payment_send", "details_share"] as const;
