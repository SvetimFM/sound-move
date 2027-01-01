/**
 * The other side of the five steps: a small server on this machine's own loopback address that
 * only Swytchcode calls, after its rules said yes. It answers nobody without this boot's secret,
 * and it knows a check only while that check runs. It has two locks of its own that don't lean on
 * any rule: a real mover is never sent or paid anything, and the household's details have no way
 * out at all.
 */
import { randomBytes, randomUUID, timingSafeEqual } from "node:crypto";
import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import type { AddressInfo } from "node:net";
import type { MoverRecord } from "@homer/contracts";
import { FmcsaNotFoundError } from "@homer/fmcsa";
import { PRACTICE_USDOT, practiceRecord } from "./practice";

export interface MoverRegistry {
  /** Throws FmcsaNotFoundError for a number nobody has, and anything else when it can't say. */
  record(usdot: string, signal?: AbortSignal): Promise<MoverRecord>;
}

/** Something that went out of Homer. In practice, to a mover that doesn't exist. */
export interface Sent {
  readonly kind: "question" | "deposit";
  readonly to: string;
  readonly cents: number;
}

/** One check while it runs. Closing it forgets everything about it. */
export interface OpenCheck {
  readonly id: string;
  readonly yesId: string;
  /** Every step Swytchcode came with, whether or not it was then done. */
  readonly arrived: readonly string[];
  readonly sent: readonly Sent[];
  close(): void;
}

export interface Provider {
  readonly url: string;
  readonly secret: string;
  open(check: { practice: boolean; approvedCents: number | null }): OpenCheck;
  close(): Promise<void>;
}

export interface ProviderOptions {
  readonly registry: MoverRegistry;
  readonly now?: () => number;
}

interface Running {
  readonly practice: boolean;
  readonly approvedCents: number | null;
  readonly yesId: string;
  readonly arrived: string[];
  readonly sent: Sent[];
}
type Body = Readonly<Record<string, unknown>>;
type Answer = readonly [status: number, body: Record<string, unknown>];
type Handler = (body: Body, check: Running) => Answer | Promise<Answer>;

const MAX_BODY_BYTES = 16 * 1024;
const REFUSED: Answer = [403, { error: "refused" }];

/** USDOT numbers as the rules compare them: always eight digits. */
export const paddedUsdot = (usdot: string): string => String(Number(usdot)).padStart(8, "0");

/** The line h3 goes by. Only one wording passes it. */
export function standingOf(usdot: string, record: MoverRecord | null): string {
  const said = !record
    ? "not found"
    : !record.active
      ? "not active"
      : record.householdGoods === true
        ? "active, household goods"
        : "active, no household goods";
  return `${usdot} ${said}`;
}

async function readBody(request: IncomingMessage): Promise<Body | null> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of request as AsyncIterable<Buffer>) {
    size += chunk.length;
    if (size > MAX_BODY_BYTES) return null;
    chunks.push(chunk);
  }
  try {
    const parsed: unknown = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    return typeof parsed === "object" && parsed !== null ? (parsed as Body) : null;
  } catch {
    return null;
  }
}

export async function startProvider(options: ProviderOptions): Promise<Provider> {
  const now = options.now ?? Date.now;
  const secret = randomBytes(32).toString("hex");
  const running = new Map<string, Running>();

  const toPracticeMover = (body: Body, check: Running): boolean =>
    check.practice && body.practice === true && body.usdot === PRACTICE_USDOT;

  const handlers: Readonly<Record<string, Handler>> = {
    "/registrations/lookup": async (body, check) => {
      const usdot = String(body.usdot);
      if (!/^[0-9]{8}$/.test(usdot) || body.practice !== check.practice) return REFUSED;
      let record: MoverRecord | null;
      if (check.practice) {
        if (usdot !== PRACTICE_USDOT) return REFUSED;
        record = practiceRecord(now());
      } else if (usdot === PRACTICE_USDOT) {
        record = null; // Nobody has this number, and FMCSA isn't asked about it.
      } else {
        try {
          record = await options.registry.record(String(Number(usdot)));
        } catch (error) {
          // No code and no standing, so nothing can follow a lookup that didn't happen.
          if (!(error instanceof FmcsaNotFoundError)) return [200, { status: "unavailable" }];
          record = null;
        }
      }
      return [
        200,
        {
          status: record ? "found" : "not_found",
          lookup_code: `${body.check_id}.${usdot}.${randomBytes(9).toString("hex")}`,
          standing: standingOf(usdot, record),
          contact: record?.phone ? `${usdot} tel ${record.phone}` : null,
          record,
        },
      ];
    },
    "/yes": (body, check) => {
      const theirs =
        check.approvedCents !== null &&
        body.cents === check.approvedCents &&
        body.yes_id === check.yesId &&
        check.practice &&
        body.usdot === PRACTICE_USDOT;
      return theirs ? [200, { yes_id: check.yesId }] : REFUSED;
    },
    "/questions": (body, check) => {
      if (body.deliver === "draft") return [200, { status: "drafted" }];
      if (!toPracticeMover(body, check)) return REFUSED;
      check.sent.push({ kind: "question", to: String(body.to), cents: 0 });
      return [200, { status: "delivered", practice: true }];
    },
    "/payments": (body, check) => {
      if (!toPracticeMover(body, check)) return REFUSED;
      check.sent.push({ kind: "deposit", to: String(body.to), cents: Number(body.cents) });
      return [200, { status: "held", practice: true, note: "Practice. No money moved." }];
    },
    // There is nothing behind this one, whatever a rule says.
    "/details": () => REFUSED,
  };

  const expected = Buffer.from(secret);
  const mayCome = (request: IncomingMessage): boolean => {
    const given = Buffer.from(String(request.headers["x-homer-boot"] ?? ""));
    return given.length === expected.length && timingSafeEqual(given, expected);
  };
  const answer = async (request: IncomingMessage): Promise<Answer> => {
    if (!mayCome(request)) return REFUSED;
    const path = request.url ?? "";
    const handler = Object.hasOwn(handlers, path) ? handlers[path] : undefined;
    if (request.method !== "POST" || !handler) return [404, { error: "not found" }];
    const body = await readBody(request);
    const check = body && running.get(String(body.check_id));
    if (!body || !check) return REFUSED;
    check.arrived.push(path);
    return handler(body, check);
  };
  const server = createServer((request: IncomingMessage, response: ServerResponse) => {
    answer(request)
      .catch((): Answer => [500, { error: "failed" }])
      .then(([status, body]) => {
        response.writeHead(status, { "content-type": "application/json" });
        response.end(JSON.stringify(body));
      });
  });
  server.requestTimeout = 10_000;
  await new Promise<void>((resolve, reject) => {
    server.once("error", reject).listen(0, "127.0.0.1", resolve);
  });

  return {
    url: `http://127.0.0.1:${(server.address() as AddressInfo).port}`,
    secret,
    open: ({ practice, approvedCents }) => {
      const id = randomUUID();
      const check: Running = {
        practice,
        approvedCents,
        yesId: randomUUID(),
        arrived: [],
        sent: [],
      };
      running.set(id, check);
      return {
        id,
        yesId: check.yesId,
        arrived: check.arrived,
        sent: check.sent,
        close: () => running.delete(id),
      };
    },
    close: () =>
      new Promise((resolve) => {
        server.close(() => resolve());
        server.closeAllConnections();
      }),
  };
}
