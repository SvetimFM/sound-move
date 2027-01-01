// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisRiskRule.schema.json

/** Which risk rule a QuoteAnalysisFlag or QuoteAnalysisCheckNote rests on (docs/briefs/phase-1d-diff-and-risk.md's risk-rule table, in the table's own order). Shared between QuoteAnalysisFlag.rule and QuoteAnalysisCheckNote.rule, since the same rule can produce either depending on whether its facts verified. */
export type QuoteAnalysisRiskRule = "vendor_not_authorized_or_out_of_service" | "broker_only" | "nonbinding_quote" | "released_value_protection" | "inventory_gaps" | "high_deposit" | "line_items_dont_add_up" | "no_total_stated" | "identifier_mismatch";

export const QuoteAnalysisRiskRuleValues = ["vendor_not_authorized_or_out_of_service", "broker_only", "nonbinding_quote", "released_value_protection", "inventory_gaps", "high_deposit", "line_items_dont_add_up", "no_total_stated", "identifier_mismatch"] as const;
