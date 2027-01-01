/**
 * What both FMCSA sources need of HTTP: a size-capped JSON read, and errors whose text never holds
 * a URL, a key or anything the other side sent. Moved here from client.ts unchanged when the open
 * data source (open-data.ts) joined it.
 */
import { FmcsaUpstreamError } from "./errors";

/** Rounds an epoch-ms instant down to the start of its UTC hour (security review L7, fix round
 * 1): the cached `checkedAt` on a VendorRegistration doesn't need, and shouldn't carry, more
 * precision than that - this is public registration data served from an up-to-24h cache, and
 * minute/second/millisecond precision on when it was *actually* fetched reveals more about this
 * gateway instance's request timing than the field's job (roughly how fresh is this) needs. */
export function roundDownToHour(epochMs: number): number {
  const date = new Date(epochMs);
  return Date.UTC(
    date.getUTCFullYear(),
    date.getUTCMonth(),
    date.getUTCDate(),
    date.getUTCHours(),
    0,
    0,
    0,
  );
}

/**
 * Reads a 200 response's body as JSON, capped at `maxResponseBytes` of actual (decoded) bytes
 * read (security review M1, fix round 1) - checked as the stream is read, not trusted from
 * Content-Length alone, so a response that keeps sending past a small or absent declared size (or,
 * over a real network, a small gzip stream that decompresses past the cap - decompression already
 * happened by the time `fetch` hands this client a stream to read) is still caught, without ever
 * materializing more than `maxResponseBytes` plus one chunk in memory. The one cheap pre-check
 * against a declared Content-Length above the cap avoids reading anything at all in the common
 * case where the server is simply honest about sending too much.
 */
export async function readCappedJson(
  response: Response,
  maxResponseBytes: number,
): Promise<unknown> {
  const declaredLength = Number(response.headers.get("content-length"));
  if (Number.isFinite(declaredLength) && declaredLength > maxResponseBytes) {
    await discardBody(response);
    throw new FmcsaUpstreamError("fmcsa response exceeded the maximum allowed size", false);
  }

  const reader = response.body?.getReader();
  if (!reader) {
    let text: string;
    try {
      text = await response.text();
    } catch {
      throw readFailure();
    }
    if (Buffer.byteLength(text, "utf-8") > maxResponseBytes) {
      throw new FmcsaUpstreamError("fmcsa response exceeded the maximum allowed size", false);
    }
    return parseJsonOrThrow(text);
  }

  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!value) continue;
      totalBytes += value.byteLength;
      if (totalBytes > maxResponseBytes) {
        await reader.cancel().catch(() => undefined);
        throw new FmcsaUpstreamError("fmcsa response exceeded the maximum allowed size", false);
      }
      chunks.push(value);
    }
  } catch (error) {
    if (error instanceof FmcsaUpstreamError) throw error;
    // A dropped socket, the per-attempt timeout or the caller's abort firing mid-body, or a corrupt
    // compressed stream: all upstream conditions, typed like any other so the route answers 502/503
    // instead of a generic 500. Fixed message: never interpolates the caught error (module note).
    await reader.cancel().catch(() => undefined);
    throw readFailure();
  }
  return parseJsonOrThrow(
    Buffer.concat(chunks.map((chunk) => Buffer.from(chunk))).toString("utf-8"),
  );
}

function readFailure(): FmcsaUpstreamError {
  return new FmcsaUpstreamError("fmcsa request failed (network error or timeout)", true);
}

/** Drops a body this client won't read, so the upstream socket closes now, not at the timeout. */
export async function discardBody(response: Response): Promise<void> {
  await response.body?.cancel().catch(() => undefined);
}

function parseJsonOrThrow(text: string): unknown {
  try {
    return JSON.parse(text);
  } catch {
    throw new FmcsaUpstreamError("fmcsa returned a response that was not valid JSON", false);
  }
}
