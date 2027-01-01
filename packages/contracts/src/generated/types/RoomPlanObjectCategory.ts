// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanObject.schema.json

/** The kind of object RoomPlan recognized. "other" covers any category this app version does not know by name, including a future RoomPlan category - never fails the scan over an unrecognized value. */
export type RoomPlanObjectCategory = "storage" | "refrigerator" | "stove" | "bed" | "sink" | "washer_dryer" | "toilet" | "bathtub" | "oven" | "dishwasher" | "table" | "sofa" | "chair" | "fireplace" | "television" | "stairs" | "other";

export const RoomPlanObjectCategoryValues = ["storage", "refrigerator", "stove", "bed", "sink", "washer_dryer", "toilet", "bathtub", "oven", "dishwasher", "table", "sofa", "chair", "fireplace", "television", "stairs", "other"] as const;
