// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import WebSocket from "ws";
import { startLocal } from "../local.js";

let service;

/** Socket with a queue: next() waits for a message, closed for the close code. */
function open(path, base = service.url, options = {}) {
  const socket = new WebSocket(base + path, options);
  const queue = [];
  const waiting = [];
  socket.on("message", (data) => {
    const message = JSON.parse(data.toString());
    if (waiting.length > 0) waiting.shift()(message);
    else queue.push(message);
  });
  socket.on("error", () => {});
  const closed = new Promise((resolve) => {
    socket.on("close", resolve);
    // The close frame is what the game reads. The local runtime can keep the TCP connection for 10 s more
    // when a room closes both sockets, and "close" waits for that.
    socket.on("open", () => socket._receiver.on("conclude", resolve));
  });
  const next = () => (queue.length > 0 ? Promise.resolve(queue.shift()) : new Promise((resolve) => waiting.push(resolve)));
  const send = (message) => socket.send(typeof message === "string" ? message : JSON.stringify(message));
  return { socket, next, closed, send, close: () => socket.close() };
}

async function pair() {
  const host = open("/v1/host");
  const { code } = await host.next();
  const guest = open(`/v1/join/${code}`);
  assert.equal((await host.next()).t, "peer");
  assert.equal((await guest.next()).t, "peer");
  return { host, guest, code };
}

before(async () => {
  service = await startLocal();
});

after(() => service.miniflare.dispose());

test("a host gets a code and both sides exchange offer, answer and candidates", async () => {
  const { host, guest, code } = await pair();
  assert.match(code, /^[0-9A-HJKMNP-TV-Z]{6}$/);
  host.send({ t: "sdp", type: "offer", sdp: "v=0 a", extra: "dropped" });
  assert.deepEqual(await guest.next(), { t: "sdp", type: "offer", sdp: "v=0 a" });
  guest.send({ t: "sdp", type: "answer", sdp: "v=0 b" });
  assert.deepEqual(await host.next(), { t: "sdp", type: "answer", sdp: "v=0 b" });
  guest.send({ t: "ice", mid: "0", cand: "candidate:1" });
  assert.deepEqual(await host.next(), { t: "ice", mid: "0", cand: "candidate:1" });
  host.close();
  assert.equal(await guest.closed, 4410);
});

test("a room is gone after use and cannot be joined again", async () => {
  const { host, guest, code } = await pair();
  guest.close();
  assert.equal(await host.closed, 4410);
  assert.equal(await open(`/v1/join/${code}`).closed, 4404);
});

test("a second guest is refused and the pair is not disturbed", async () => {
  const { host, guest, code } = await pair();
  assert.equal(await open(`/v1/join/${code}`).closed, 4409);
  host.send({ t: "sdp", type: "offer", sdp: "still here" });
  assert.equal((await guest.next()).sdp, "still here");
  host.close();
  await guest.closed;
});

test("unknown and malformed codes have no room", async () => {
  for (const code of ["000000", "ABC", "abcdef", "ILOU00", "", "ABCDEFG"]) {
    assert.equal(await open(`/v1/join/${code}`).closed, 4404, code);
  }
});

test("bad messages end the room", async () => {
  const bad = [
    "no json",
    "null",
    { t: "sdp", type: "answer", sdp: "a host may only offer" },
    { t: "sdp", type: "offer" },
    { t: "chat", text: "hello" },
    { t: "ice", mid: 0, cand: "x" },
    { t: "sdp", type: "offer", sdp: "x".repeat(4096) },
  ];
  for (const message of bad) {
    const { host, guest } = await pair();
    host.send(message);
    assert.equal(await host.closed, 4400);
    assert.equal(await guest.closed, 4400);
  }
});

test("a host cannot talk to an empty room", async () => {
  const host = open("/v1/host");
  await host.next();
  host.send({ t: "sdp", type: "offer", sdp: "x" });
  assert.equal(await host.closed, 4400);
});

test("the number of messages per side is limited", async () => {
  const { host, guest } = await pair();
  for (let i = 0; i < 65; i += 1) host.send({ t: "ice", mid: "0", cand: String(i) });
  assert.equal(await host.closed, 4400);
  assert.equal(await guest.closed, 4400);
});

test("other protocol versions, web pages and plain requests are refused", async () => {
  assert.equal(await open("/v2/host").closed, 4426);
  const http = service.url.replace("ws:", "http:");
  assert.equal((await fetch(`${http}/v1/host`)).status, 426);
  assert.equal((await fetch(http)).status, 404);
  const page = open("/v1/host", service.url, { origin: "https://example.com" });
  assert.equal(await page.closed, 1006);
});

test("each address has a limit for hosting and for joining", async () => {
  const strict = await startLocal({ hostLimit: 1, joinLimit: 2 });
  try {
    await open("/v1/host", strict.url).next();
    assert.equal(await open("/v1/host", strict.url).closed, 4429);
    assert.equal(await open("/v1/join/000000", strict.url).closed, 4404);
    assert.equal(await open("/v1/join/000000", strict.url).closed, 4404);
    assert.equal(await open("/v1/join/000000", strict.url).closed, 4429);
  } finally {
    await strict.miniflare.dispose();
  }
});

test("a room without a guest expires", async () => {
  const hurried = await startLocal({ bindings: { ROOM_TTL_MS: 200 } });
  try {
    const host = open("/v1/host", hurried.url);
    const { code } = await host.next();
    assert.equal(await host.closed, 4408);
    assert.equal(await open(`/v1/join/${code}`, hurried.url).closed, 4404);
  } finally {
    await hurried.miniflare.dispose();
  }
});

test("a room in use stores no messages, codes or addresses", async () => {
  const { host, guest, code } = await pair();
  host.send({ t: "sdp", type: "offer", sdp: "v=0" });
  await guest.next();
  const storage = await service.miniflare.unsafeGetDurableObjectStorage("", "Room", { name: code });
  // Bookkeeping of the runtime (the alarm) and of the local simulator; a stored value would add _cf_KV.
  const own = ["_cf_METADATA", "_cf_ALARM", "__miniflare_do_name"];
  const tables = (await storage.exec("SELECT name FROM sqlite_master")).map((row) => row.name);
  assert.deepEqual(tables.filter((name) => !own.includes(name)), []);
  host.close();
  await guest.closed;
});
