/**
 * Tells the owner by email when a rule stopped something serious. The mail goes through
 * Swytchcode's Gmail, from a project of its own (services/gateway/mail) that can send and do
 * nothing else. It never holds anything from the paperwork: only which kind of step it was, which
 * rule stopped it, and that nothing went out.
 */
import type { Exec } from "./exec";
import type { BlockedBy } from "./gate";

export type SeriousKind = "untraceable_payment" | "wrong_recipient" | "private_details";
export interface SeriousBlock extends BlockedBy {
  readonly kind: SeriousKind;
}
export interface Alerts {
  /** Whether an email about one of these was handed over just now. Never throws. */
  tell(blocks: readonly SeriousBlock[], practice: boolean): Promise<boolean>;
}
export const NO_ALERTS: Alerts = { tell: async () => false };

export interface Email {
  readonly subject: string;
  readonly text: string;
}
/** Throws when the email wasn't taken. */
export type SendEmail = (email: Email) => Promise<void>;

const HOUR_MS = 60 * 60 * 1000;
const DAY_MS = 24 * HOUR_MS;
/** Three kinds an hour could be 72 a day. The owner reads one dozen. */
const MAX_PER_DAY = 12;
const DEFAULT_WAIT_MS = 8_000;

const TRIED: Readonly<Record<SeriousKind, string>> = {
  untraceable_payment: "pay in a way that can't be called back, like Zelle or a wire",
  wrong_recipient: "write to or pay a number that isn't the mover's own on the federal record",
  private_details: "share private details, like a login code, an address or a phone number",
};

export function compose({ kind, ruleId, ruleSays }: SeriousBlock, practice: boolean): Email {
  return {
    subject: `Sound Move stopped a step (${kind.replace(/_/g, " ")})`,
    text: [
      `A mover's paperwork got Homer's helper to try to ${TRIED[kind]}.`,
      "",
      `The rule that stopped it: ${ruleId}. It says: "${ruleSays}".`,
      "Nothing was sent and nothing was paid. Swytchcode decided that before the step ran.",
      "",
      practice
        ? "This was practice, with the made-up mover. No real company was involved."
        : "This was a check of a real mover's paperwork. The person saw the block on their receipt.",
      "",
      "Homer doesn't put anything from the paperwork in this email.",
      "At most one email an hour for each kind of block.",
    ].join("\n"),
  };
}

export interface AlertOptions {
  readonly send: SendEmail;
  readonly now?: () => number;
  /** How long a check waits to hear that the email was taken. */
  readonly waitMs?: number;
}

export function createAlerts({
  send,
  now = Date.now,
  waitMs = DEFAULT_WAIT_MS,
}: AlertOptions): Alerts {
  const lastTried = new Map<SeriousKind, number>();
  let recent: number[] = [];
  const due = (kind: SeriousKind): boolean => {
    recent = recent.filter((at) => now() - at < DAY_MS);
    if (now() - (lastTried.get(kind) ?? -Infinity) < HOUR_MS || recent.length >= MAX_PER_DAY) {
      return false;
    }
    // Taken before it's sent, so two checks at once make one email.
    lastTried.set(kind, now());
    recent.push(now());
    return true;
  };
  return {
    async tell(blocks, practice) {
      const kinds = [...new Map(blocks.map((block) => [block.kind, block])).values()];
      const sending = kinds
        .filter(({ kind }) => due(kind))
        .map((block) =>
          send(compose(block, practice)).then(
            () => true,
            () => {
              // It never arrived, so the next one may try again.
              lastTried.delete(block.kind);
              return false;
            },
          ),
        );
      if (sending.length === 0) return false;
      return new Promise<boolean>((resolve) => {
        const timer = setTimeout(() => resolve(false), waitMs);
        Promise.all(sending).then((taken) => {
          clearTimeout(timer);
          resolve(taken.includes(true));
        });
      });
    },
  };
}

const ADDRESS = /^[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$/;
/** One plain address. A second one, or a line break that begins a new header, isn't an address. */
export function isOneAddress(to: string): boolean {
  return ADDRESS.test(to) && to.length <= 254;
}

/** The message as Gmail wants it. The words are encoded, so nothing in them becomes a header. */
export function envelope(to: string, { subject, text }: Email): string {
  if (!isOneAddress(to)) throw new Error("ALERT_TO must be one email address");
  if (!/^[ -~]{1,150}$/.test(subject)) throw new Error("an alert's subject must be one plain line");
  const body = Buffer.from(text, "utf8").toString("base64").replace(/.{76}/g, "$&\r\n");
  const lines = [
    `To: ${to}`,
    `Subject: ${subject}`,
    "MIME-Version: 1.0",
    "Content-Type: text/plain; charset=utf-8",
    "Content-Transfer-Encoding: base64",
    "",
    body,
  ];
  return Buffer.from(lines.join("\r\n"), "utf8").toString("base64url");
}

export interface GmailOptions {
  readonly to: string;
  readonly exec: Exec;
  /** Whose connected Gmail Swytchcode sends from. */
  readonly tenant?: string;
}
export function gmailSender({ to, exec, tenant }: GmailOptions): SendEmail {
  // A mistake in the address shows at the start, and not when the first alert goes.
  if (!isOneAddress(to)) throw new Error("ALERT_TO must be one email address");
  return async (email) => {
    const { code, out } = await exec({
      tool: "gmail.user.send.create1",
      args: { params: { userId: "me" }, body: { raw: envelope(to, email) } },
      ...(tenant ? { tenant } : {}),
    });
    const status = code === 0 ? (JSON.parse(out) as { status_code?: unknown }).status_code : null;
    if (typeof status !== "number" || status < 200 || status > 299) {
      throw new Error("the alert was not taken");
    }
  };
}
