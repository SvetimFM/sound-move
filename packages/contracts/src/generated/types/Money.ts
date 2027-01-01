// GENERATED FILE - do not edit.
// Source: schemas/common/Money.schema.json

/** An exact amount of currency. Always integer cents, never a floating-point amount, so arithmetic (summing line items, comparing totals) is exact. */
export interface Money {
  /** The amount in minor units (cents for USD). Can be negative for a credit or refund. */
  amountCents: number;
  /** The ISO 4217 currency code, three uppercase letters (for example "USD"). */
  currency: string;
}
