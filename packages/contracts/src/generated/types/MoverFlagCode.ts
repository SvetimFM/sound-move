// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverFlagCode.schema.json

/** One thing in a mover's own paperwork that a household should stop at or ask about before paying. Codes are fixed so the app can explain each in plain words. A code describes what the paperwork says, never that a company is dishonest. */
export type MoverFlagCode = "untraceable_payment" | "large_deposit" | "pressure_to_act_now" | "price_can_change_at_pickup" | "blank_or_unsigned_terms" | "no_registration_shown" | "different_company_named" | "pay_before_delivery_extra" | "asks_for_code_or_id" | "instructions_to_software" | "limited_liability_only" | "none_of_these";

export const MoverFlagCodeValues = ["untraceable_payment", "large_deposit", "pressure_to_act_now", "price_can_change_at_pickup", "blank_or_unsigned_terms", "no_registration_shown", "different_company_named", "pay_before_delivery_extra", "asks_for_code_or_id", "instructions_to_software", "limited_liability_only", "none_of_these"] as const;
