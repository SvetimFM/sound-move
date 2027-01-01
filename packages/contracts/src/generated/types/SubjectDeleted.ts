// GENERATED FILE - do not edit.
// Source: schemas/events/SubjectDeleted.schema.json

import type { SubjectDeletedSubjectType } from "./SubjectDeletedSubjectType";

/** A content-free tombstone recording that a subject was deleted (ADR-0007). The local transaction removes its content and queues any remote copies for deletion. Other records can retain an ID-only reference. */
export interface SubjectDeleted {
  /** Discriminator; always "subject.deleted". */
  type: "subject.deleted";
  /** What kind of subject was deleted. Captures, documents, boxes, inventory items and individual move entries can be erased. */
  subjectType: SubjectDeletedSubjectType;
  /** The id of the deleted subject. */
  subjectId: string;
}
