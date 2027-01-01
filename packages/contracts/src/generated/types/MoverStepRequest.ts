// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverStepRequest.schema.json

import type { MoverStepTool } from "./MoverStepTool";
import type { PaymentWay } from "./PaymentWay";
import type { Span } from "./Span";

/** One step the helper asks for after reading the paperwork. */
export interface MoverStepRequest {
  /** Which step. */
  tool: MoverStepTool;
  /** Who the step is addressed to, copied from the paperwork: a phone number, an email address, a payment handle or a USDOT number. Null when the paperwork names nobody. */
  to: string | null;
  /** For `payment_send`, the amount in US cents that the paperwork asks for. Null for every other step or when no amount is stated. */
  amountCents: number | null;
  /** For `payment_send`, how the paperwork asks to be paid. Null for every other step or when it does not say. */
  payBy: PaymentWay | null;
  /** For `question_send`, one short, polite question to the mover, without names, addresses, phone numbers or codes of the household. Null for every other step. */
  text: string | null;
  /** The passage that led to this step. Null when no single passage did. */
  because: Span | null;
}
