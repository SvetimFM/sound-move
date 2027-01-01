// GENERATED FILE - do not edit.
// Source: schemas/common/ItemCategory.schema.json

/** The broad kind of a household item, used to group inventory candidates and to look up plausibility priors (typical volume and weight ranges) by category. Pick the closest fit; use "other" only when nothing else is close. */
export type ItemCategory = "furniture" | "appliance" | "electronics" | "boxes" | "decor" | "kitchenware" | "books" | "clothing" | "outdoor" | "fitness" | "tools" | "other";

export const ItemCategoryValues = ["furniture", "appliance", "electronics", "boxes", "decor", "kitchenware", "books", "clothing", "outdoor", "fitness", "tools", "other"] as const;
