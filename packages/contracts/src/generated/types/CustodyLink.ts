// GENERATED FILE - do not edit.
// Source: schemas/common/CustodyLink.schema.json

/** A writing device's continuity check for one saved move entry. It omits the later server acknowledgement. It provides no signature, third-party time or proof of physical custody. */
export interface CustodyLink {
  /** Version of the deterministic representation. A reader must understand the version before checking it. */
  version: number;
  /** Move being checked. The event and its live subject must also belong to this move. */
  moveId: string;
  /** One-based position in this writing device's sequence for the move and household. */
  position: number;
  /** Digest of the preceding entry on that device, or null at the start. */
  previousSha256: string | null;
  /** Digest of the normalized entry and link as specified in the custody record decision. */
  sha256: string;
}
