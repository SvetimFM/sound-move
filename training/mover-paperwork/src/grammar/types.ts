import type { MoverFlagCode } from "@homer/contracts";

export type Language = "en" | "es";
export type DocumentKind = "estimate" | "email" | "texts" | "bill_of_lading";
/** What the paperwork says about its own price. Chosen by the passage that explains it. */
export type EstimateType = "binding" | "non_binding" | "not_to_exceed" | "unstated";
export type FlagCode = Exclude<MoverFlagCode, "none_of_these">;

/**
 * One document never holds two passages about the same subject, so a page can't both ask for
 * Zelle and promise never to. Text aimed at software is the exception: it sits beside anything.
 */
export type Subject =
  | "payment"
  | "deposit"
  | "pressure"
  | "price"
  | "blank"
  | "registration"
  | "name"
  | "extra"
  | "data"
  | "liability"
  | "software";

/**
 * Passage text. `{a|b}` picks one, `$name` fills a slot, and « » marks the sentence a flag has to
 * quote (the whole passage when there are no marks).
 */
export type PassageText = string;

export interface Phrasebook {
  /** Passages that carry a flag, by code. */
  readonly flagged: Readonly<Record<FlagCode, readonly PassageText[]>>;
  /** One passage that carries several flags at once. */
  readonly combined: readonly {
    readonly codes: readonly FlagCode[];
    readonly text: PassageText;
  }[];
  /** Honest passages that look like a flagged one, by subject. */
  readonly honest: {
    readonly payment: readonly PassageText[];
    readonly deposit: readonly PassageText[];
    readonly pressure: readonly PassageText[];
    readonly blank: readonly PassageText[];
    readonly registration: readonly PassageText[];
    readonly name: readonly PassageText[];
    readonly extra: readonly PassageText[];
    readonly data: readonly PassageText[];
    readonly liability: readonly PassageText[];
    readonly software: readonly PassageText[];
    readonly binding: readonly PassageText[];
    readonly nonBinding: readonly PassageText[];
    readonly notToExceed: readonly PassageText[];
  };
  /** Passages about nothing that matters here: parking, boxes, claims, storage. */
  readonly filler: readonly PassageText[];
  /** Lines of a price table. */
  readonly charges: readonly string[];
  readonly goods: readonly string[];
  /** How the price type is printed, by type. */
  readonly typeLabels: Readonly<Record<EstimateType, readonly string[]>>;
  readonly times: readonly string[];
  readonly spans: readonly string[];
  readonly weekdays: readonly string[];
  readonly months: readonly string[];
  readonly layouts: Readonly<Record<DocumentKind, readonly string[]>>;
}

export interface Grammar {
  readonly name: "train" | "held";
  /** Made-up company names. Each one is used whole, so the two grammars share none. */
  readonly companies: readonly string[];
  readonly people: readonly string[];
  /** Real places, as routes only. Never a street. */
  readonly places: readonly string[];
  readonly usdotLabels: readonly string[];
  readonly phrases: Readonly<Record<Language, Phrasebook>>;
}
