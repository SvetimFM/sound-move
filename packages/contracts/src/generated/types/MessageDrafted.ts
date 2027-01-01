// GENERATED FILE - do not edit.
// Source: schemas/events/MessageDrafted.schema.json

/** A "Questions to send this mover" email was drafted (docs/briefs/phase-2c-questions-to-send.md, journey stage 6: "one tap drafts a short email from the structured facts"). The draft is a deterministic template over already-committed facts - never a model call - built by HomerDomain's MessageDraftBuilder from a quote's risk flags and check notes. Lives on the quote's own document stream, like quote.extracted and quote.analyzed: one document can have many drafts over time (negotiation history), each its own event with its own messageId. A later message.sent on the same stream, carrying the same messageId, records that this particular draft actually went out. */
export interface MessageDrafted {
  /** Discriminator; always "message.drafted". */
  type: "message.drafted";
  /** This draft's own id, so a later message.sent event can reference exactly which draft went out. */
  messageId: string;
  /** The quote document this draft's questions were built from. */
  documentId: string;
  /** The move this quote belongs to. */
  moveId: string;
  /** The mover's name, as stated on the quote. Null when the quote doesn't state one. */
  vendorName: string | null;
  /** The drafted email's subject line. */
  subject: string;
  /** The template body for the selected questions: a greeting, the move in one line, the questions as a numbered list, and a polite close. Never the user's own edits (see `userEdited`). The template never adds a street address (recipients see only cities), and class E data is redacted at commit as a second line of defense. */
  body: string;
  /** The stable ids of the questions the user kept ticked for this draft, in the order they appear in the body - a question the user unticked before sending is simply absent here. */
  questionIds: (string)[];
  /** The mover's email address, pre-filled only when the quote states one as a verified fact. Null when the quote doesn't state one - the To field is then left empty for the user to fill in. */
  recipientEmail: string | null;
  /** True when the user edited the preview before sending. Then `body` is the template text for the selected questions, not the user's edited words: those stay only in the user's own mail app. Homer never syncs free text the user typed into a message, because redaction is pattern-based and could miss a code written in an unusual way. */
  userEdited: boolean;
}
