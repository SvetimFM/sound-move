// GENERATED FILE - do not edit.
// Source: schemas/events/HomeSizeSet.schema.json

import type { AreaRange } from "./AreaRange";

/** The user told Homer roughly how big a home is, from a small skippable card ('How big is the new place?' / 'How big is your current place?') with bands to tap rather than typing (docs/briefs/phase-2b-make-everything-fit.md). Applies to any home - origin or destination. Homes belong to the household stream, like `home.added` (docs/architecture/domain-model.md Streams), so this carries no stream id of its own beyond `homeId`. `floorArea` is always a range: the UI derives it from whichever band the user tapped (HomerDomain's HomeSizeBand table), so the ledger always stores one honest shape rather than a separate 'band' fact that would just restate the same thing less precisely. */
export interface HomeSizeSet {
  /** Discriminator; always "home.size_set". */
  type: "home.size_set";
  /** The id of the home this size applies to. */
  homeId: string;
  /** The number of bedrooms, 0 for a studio. The top band ("4+") is recorded as 4. */
  bedrooms: number;
  /** The home's approximate total floor area. */
  floorArea: AreaRange;
  /** Whether the home has a garage available for storage. */
  hasGarage: boolean;
  /** Whether the home has a basement (or attic) available for storage. */
  hasBasement: boolean;
  /** Whether the household already has a separate storage unit for this home. */
  hasStorageUnit: boolean;
}
