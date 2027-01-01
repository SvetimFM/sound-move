// Keeps one support message for 90 days. Read them with:
//   npx wrangler kv key list --binding SUPPORT --remote
const DAY = 86_400;
const KEEP_SECONDS = 90 * DAY;
const PER_HOUR = 5;
const PER_DAY = 200;

const say = (request, status, text) => {
  // Without JavaScript the browser shows this answer as a page, so it has to read like one.
  const wantsPage = (request.headers.get("accept") ?? "").includes("text/html");
  return new Response(wantsPage ? `${text}\n` : JSON.stringify({ message: text }), {
    status,
    headers: {
      "content-type": wantsPage ? "text/plain; charset=utf-8" : "application/json",
      "cache-control": "no-store",
    },
  });
};

const hashed = async (text) => {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)]
    .slice(0, 12)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
};

const bumped = async (store, key, seconds) => {
  const count = Number((await store.get(key)) ?? 0) + 1;
  await store.put(key, String(count), { expirationTtl: seconds });
  return count;
};

export async function onRequestPost({ request, env }) {
  const origin = request.headers.get("origin");
  if (origin && origin !== new URL(request.url).origin)
    return say(request, 403, "Please write from the Support page.");
  if (Number(request.headers.get("content-length") ?? 0) > 20_000)
    return say(request, 413, "That's too long.");
  let form;
  try {
    form = await request.formData();
  } catch {
    return say(request, 400, "That didn't arrive in one piece. Please try again.");
  }
  const field = (name, most) => {
    const value = form.get(name);
    return typeof value === "string" ? value.trim().slice(0, most) : "";
  };
  if (field("website", 10)) return say(request, 200, "Sent. Thank you.");
  const message = field("message", 3000);
  if (message.length < 3) return say(request, 400, "Please write what happened.");
  const reply = field("reply", 200);
  if (reply && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(reply))
    return say(request, 400, "That email address has a typo in it.");

  const day = new Date().toISOString().slice(0, 10);
  const who = await hashed(`${day}|${request.headers.get("cf-connecting-ip") ?? "unknown"}`);
  if (
    (await bumped(env.SUPPORT, `limit:${who}`, 3600)) > PER_HOUR ||
    (await bumped(env.SUPPORT, `limit:day:${day}`, 2 * DAY)) > PER_DAY
  )
    return say(request, 429, "Too many messages right now. Please try again later.");

  const at = new Date().toISOString();
  await env.SUPPORT.put(
    `message:${at}:${crypto.randomUUID()}`,
    JSON.stringify({ at, message, device: field("device", 120), reply }),
    { expirationTtl: KEEP_SECONDS },
  );
  return say(request, 200, "Sent. Thank you.");
}
