/** What the mover check reads from the environment. ../env.ts calls this, once, at the start. A
 * mistake is named by its variable and never with its value, because most of these are keys. */
import { isOneAddress } from "./alerts";

export interface MailEnv {
  /** The one address alerts go to. */
  readonly to: string;
  /** The key of the workspace the mail is sent from. Null on a computer that's signed in. */
  readonly token: string | null;
  readonly workspace: string;
  /** Under which name the sending Gmail account is connected there. */
  readonly tenant: string | null;
}
export interface ErrandsEnv {
  /** The key of Swytchcode's workspace `homer`. Null means no key: fine on a computer that's signed
   * in, and in production no mover checks at all. */
  readonly token: string | null;
  /** The Swytchcode program, when it isn't where npm or the image put it. */
  readonly program: string | null;
  /** Null means blocked steps are on the receipt and nobody gets an email. */
  readonly mail: MailEnv | null;
  /** Which websites may use the practice route. None means it is closed. */
  readonly tryOrigins: readonly string[];
  readonly tryDailyBudgetUsd: number;
}

type Source = Readonly<Record<string, string | undefined>>;
const DEFAULT_TRY_BUDGET_USD = 2;

export function loadErrandsEnv(source: Source, fail: (message: string) => never): ErrandsEnv {
  const read = (name: string): string | null => source[name]?.trim() || null;
  const key = (name: string): string | null => {
    const value = read(name);
    // With anything else as its key, Swytchcode still answers, and counts for nobody.
    if (value !== null && !/^swy_key_[A-Za-z0-9_-]+$/.test(value)) {
      return fail(`${name} is not a Swytchcode key. Those start with swy_key_.`);
    }
    return value;
  };
  const origin = (value: string): string => {
    const url = URL.canParse(value) ? new URL(value) : null;
    const local = url?.hostname === "localhost" || url?.hostname === "127.0.0.1";
    if (!url || url.origin !== value || (url.protocol !== "https:" && !local)) {
      return fail(
        "TRY_ALLOWED_ORIGINS must be origins like https://example.com, with commas between",
      );
    }
    return value;
  };

  const to = read("ALERT_TO");
  if (to !== null && !isOneAddress(to)) fail("ALERT_TO must be one email address");
  const workspace = read("ALERT_WORKSPACE");
  if (to !== null && !/^[a-z0-9][a-z0-9-]{1,39}$/.test(workspace ?? "")) {
    fail("ALERT_WORKSPACE must name the Swytchcode workspace that alerts are sent from");
  }
  const budget = Number(read("TRY_DAILY_BUDGET_USD") ?? DEFAULT_TRY_BUDGET_USD);
  if (!Number.isFinite(budget) || budget <= 0)
    fail("TRY_DAILY_BUDGET_USD must be a positive number");
  return {
    token: key("SWYTCHCODE_TOKEN"),
    program: read("SWYTCHCODE_PROGRAM"),
    mail:
      to !== null && workspace !== null
        ? { to, workspace, token: key("ALERT_SWYTCHCODE_TOKEN"), tenant: read("ALERT_TENANT") }
        : null,
    tryOrigins: (read("TRY_ALLOWED_ORIGINS") ?? "")
      .split(",")
      .map((entry) => entry.trim())
      .filter((entry) => entry.length > 0)
      .map(origin),
    tryDailyBudgetUsd: budget,
  };
}
