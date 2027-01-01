// GENERATED FILE - do not edit.
// Source: schemas/common/OfferPieceCount.schema.json

/** Count the household found for a particular inventory line on the offer. Zero is an explicit omission. Labels remain in inventory. */
export interface OfferPieceCount {
  /** Live inventory identity checked by the household. */
  itemId: string;
  /** Units recorded on this version of the offer. */
  quantity: number;
}
