// GENERATED FILE - do not edit.
// Source: schemas/events/HouseholdCreated.schema.json

/** A household was created. The app appends this silently on first launch, before the user has named anything, so the household stream always starts with a well-defined first event. */
export interface HouseholdCreated {
  /** Discriminator; always "household.created". */
  type: "household.created";
  /** A display name for the household, when one has been given (for example "The Riveras"). Null when the household has not been named yet. */
  name: string | null;
}
