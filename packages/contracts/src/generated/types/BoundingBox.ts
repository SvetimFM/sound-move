// GENERATED FILE - do not edit.
// Source: schemas/common/BoundingBox.schema.json

/** A rectangle within one image, normalized to the image's own width and height so it does not depend on the image's actual pixel dimensions: (0,0) is the top-left corner and (1,1) is the bottom-right corner. `x + width` and `y + height` must each be at most 1 (the box stays inside the image) - checked by code, since JSON Schema cannot express a sum of two fields. */
export interface BoundingBox {
  /** The box's left edge, as a fraction of the image width (0 = left edge, 1 = right edge). */
  x: number;
  /** The box's top edge, as a fraction of the image height (0 = top edge, 1 = bottom edge). */
  y: number;
  /** The box's width, as a fraction of the image width. */
  width: number;
  /** The box's height, as a fraction of the image height. */
  height: number;
}
