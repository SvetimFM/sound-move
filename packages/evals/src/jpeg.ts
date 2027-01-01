/**
 * Security review M1: the JPEG marker walker moved into packages/ai (it's also needed there now,
 * for the gateway's own real-dimension check and metadata-stripping before an image ever reaches
 * a model provider - packages/ai/src/image-attachment.ts). Re-exported here so
 * packages/evals/src/corpus.ts and this package's own tests don't need to import `@homer/ai`
 * directly just for this.
 */
export type { JpegDimensions } from "@homer/ai";
export { readJpegDimensions } from "@homer/ai";
