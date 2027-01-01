// GENERATED FILE - do not edit.
// Source: schemas/common/DocumentKind.schema.json

/** The kind of ingested document (docs/glossary.md: Document). Used by classify_document's output and anywhere code branches on what a document is. */
export type DocumentKind = "quote" | "estimate" | "order_for_service" | "bill_of_lading" | "inventory" | "invoice" | "receipt" | "email" | "message" | "rental_reservation" | "labor_booking" | "insurance" | "warranty" | "other";

export const DocumentKindValues = ["quote", "estimate", "order_for_service", "bill_of_lading", "inventory", "invoice", "receipt", "email", "message", "rental_reservation", "labor_booking", "insurance", "warranty", "other"] as const;
