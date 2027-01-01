// Safari plays a video only from a server that answers in ranges, and Pages' own files don't.
export async function onRequest({ request, env }) {
  if (request.method !== "GET" && request.method !== "HEAD")
    return new Response(null, { status: 405, headers: { allow: "GET, HEAD" } });
  const whole = await env.ASSETS.fetch(new URL("/film.mp4", request.url));
  if (!whole.ok) return whole;
  const film = await whole.arrayBuffer();
  const size = film.byteLength;
  const headers = {
    "content-type": "video/mp4",
    "accept-ranges": "bytes",
    "cache-control": "public, max-age=3600",
    "x-content-type-options": "nosniff",
  };
  const asked = /^bytes=(\d*)-(\d*)$/.exec(request.headers.get("range") ?? "");
  if (!asked || (!asked[1] && !asked[2]))
    return new Response(request.method === "HEAD" ? null : film, {
      headers: { ...headers, "content-length": String(size) },
    });
  // "bytes=-500" means the last 500.
  const from = asked[1] ? Number(asked[1]) : Math.max(0, size - Number(asked[2]));
  const to = asked[1] && asked[2] ? Math.min(Number(asked[2]), size - 1) : size - 1;
  if (from > to)
    return new Response(null, { status: 416, headers: { "content-range": `bytes */${size}` } });
  return new Response(request.method === "HEAD" ? null : film.slice(from, to + 1), {
    status: 206,
    headers: {
      ...headers,
      "content-range": `bytes ${from}-${to}/${size}`,
      "content-length": String(to - from + 1),
    },
  });
}
