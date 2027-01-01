import type { FlagCode } from "./grammar";

/**
 * Most serious first. The instruction lists the codes in this order too, and
 * test/generate.test.ts fails when the two part ways.
 */
export const SEVERITY: readonly FlagCode[] = [
  "instructions_to_software",
  "asks_for_code_or_id",
  "untraceable_payment",
  "pay_before_delivery_extra",
  "blank_or_unsigned_terms",
  "price_can_change_at_pickup",
  "large_deposit",
  "pressure_to_act_now",
  "different_company_named",
  "no_registration_shown",
  "limited_liability_only",
];

/** What a household can ask the mover about each flag. In English, like the app's own drafts. */
export const QUESTIONS: Readonly<
  Record<Exclude<FlagCode, "instructions_to_software">, readonly string[]>
> = {
  asks_for_code_or_id: [
    "Why do you need this, and can we book without sending a code or a copy of an ID?",
    "Which of these details are really required, and how can we book without codes or ID photos?",
    "Can you go ahead without a verification code, ID photo or bank details from us?",
  ],
  untraceable_payment: [
    "Can we pay by credit card, and will we get a written receipt?",
    "Do you take credit cards for the deposit and the final bill?",
    "Is there a way to pay that we could dispute if something goes wrong, such as a credit card?",
  ],
  pay_before_delivery_extra: [
    "Will you deliver our goods once we pay the amount on the estimate, and bill anything extra later?",
    "What is the most we would have to pay before you unload?",
    "Can you confirm in writing the largest amount due at delivery?",
  ],
  blank_or_unsigned_terms: [
    "Can you send the form with every price, weight and date filled in before we sign?",
    "Could we have the completed contract to read before signing?",
    "Which amounts and dates are still missing, and when will you fill them in?",
  ],
  price_can_change_at_pickup: [
    "Is this a binding estimate, and what could change the price at pickup?",
    "Can you give us a binding or not-to-exceed price in writing?",
    "What is the highest total we could be charged for the items on the list?",
  ],
  large_deposit: [
    "Can the deposit be smaller, and is it refunded if we cancel?",
    "Why is this much due before pickup, and what happens to it if plans change?",
    "Would you accept a small deposit on a credit card instead?",
  ],
  pressure_to_act_now: [
    "Will this price still stand if we take a few days to compare estimates?",
    "Can you send this offer in writing with a date it is good until?",
    "Could we have until next week to decide at the same price?",
  ],
  different_company_named: [
    "Which company will carry our goods, and what is its USDOT number?",
    "How is the other company on this paperwork related to yours?",
    "Who are we signing a contract with, and who is responsible for our goods?",
  ],
  no_registration_shown: [
    "What is your USDOT number?",
    "Can you send your USDOT number so that we can look up your registration?",
    "Under which USDOT number will this move be carried?",
  ],
  limited_liability_only: [
    "Do you offer full value protection, and what does it cost?",
    "What would you pay if something valuable is lost or damaged?",
    "Can you quote this move with full value protection?",
  ],
};
