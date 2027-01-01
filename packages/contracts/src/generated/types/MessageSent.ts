// GENERATED FILE - do not edit.
// Source: schemas/events/MessageSent.schema.json

/** A drafted "Questions to send this mover" email was actually sent (docs/briefs/phase-2c-questions-to-send.md). Committed only once the user's own mail app reports the message as sent - Homer never sends mail itself, so this event exists only to record that it happened, not to cause it. Lives on the same quote document stream as the message.drafted event it refers to, keyed by the same messageId. */
export interface MessageSent {
  /** Discriminator; always "message.sent". */
  type: "message.sent";
  /** The id of the message.drafted event this records the sending of. */
  messageId: string;
  /** The quote document this message belongs to, the same as its message.drafted event's own documentId. */
  documentId: string;
  /** When the mail composer reported the message as sent, from the device's own clock. */
  sentAt: string;
}
