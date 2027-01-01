// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadLinked.schema.json

/** An explicit association between a prospect and one recorded offer. Deleting an association cannot delete that offer. */
export interface MoverLeadLinked {
  /** Event discriminator. */
  type: "mover.lead_linked";
  /** The move this record belongs to. */
  moveId: string;
  /** Original prospect entry. */
  leadId: string;
  /** Exact company details reviewed. */
  profileId: string;
  /** Exact offer or revision linked to this company. */
  offerId: string;
}
