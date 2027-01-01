// GENERATED FILE - do not edit.
// Source: schemas/events/DocumentReceived.schema.json

import type { DocumentReceivedChannel } from "./DocumentReceivedChannel";

/** A document (for example a mover's quote PDF) was ingested, either through the share extension's App Group inbox or an in-app file import. Documents get their own stream, keyed by documentId, like captures - so the classification and quote facts extracted from one document never touch any other event. Only the document's plaintext hash is recorded here; its bytes live in the encrypted blob store (ios/Packages/HomerData), the same as a capture's image. */
export interface DocumentReceived {
  /** Discriminator; always "document.received". */
  type: "document.received";
  /** The id of the document that was received, and of its own event stream. */
  documentId: string;
  /** The move this document was ingested for. */
  moveId: string;
  /** The SHA-256 hash, as 64 lowercase hex characters, of the document's plaintext bytes - taken before encryption, so it verifies what the document actually contains regardless of which device holds the key. */
  sha256: string;
  /** The number of pages in the document, from the on-device PDF text extraction pass. */
  pageCount: number;
  /** The size in bytes of the document's plaintext file, before encryption. */
  byteCount: number;
  /** How this document reached the app. */
  channel: DocumentReceivedChannel;
  /** When the app finished importing the document, from the device's own clock. */
  receivedAt: string;
}
