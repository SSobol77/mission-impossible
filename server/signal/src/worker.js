// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
/**
 * Signalling for internet duels (docs/12-multiplayer.md section 2.2).
 *
 * Two games find each other by a room code and exchange WebRTC session descriptions and ICE candidates
 * here; the game traffic never passes through. A room is one Durable Object: two sockets at most, one
 * guest per room, closed after ROOM_TTL_MS. Nothing but the expiry time is stored, nothing is logged.
 *
 * Client -> server: {"t":"sdp","type":"offer"|"answer","sdp":"..."}, {"t":"ice","mid":"...","cand":"..."}
 * Server -> client: {"t":"room","code":"..."}, {"t":"peer","ice":[...]}, and the messages of the peer.
 * Errors arrive as WebSocket close codes, because game clients cannot read the HTTP status.
 */
import { DurableObject } from "cloudflare:workers";
import {
  CLOSE,
  MAX_MESSAGES,
  PROTOCOL,
  ROOM_TTL_MS,
  cleanMessage,
  isCode,
  randomCode,
  usableIceServers,
} from "./protocol.js";

const CODE_ATTEMPTS = 5;
/** Covers a long session with rematches; a relayed duel ends when its credentials do. */
const TURN_TTL_S = 2 * 60 * 60;
const TURN_API = "https://rtc.live.cloudflare.com/v1/turn/keys";

async function iceServers(env) {
  const stun = env.STUN_URL ? [{ urls: [env.STUN_URL] }] : [];
  if (!env.TURN_KEY_ID || !env.TURN_KEY_API_TOKEN) return stun;
  try {
    const response = await fetch(`${TURN_API}/${env.TURN_KEY_ID}/credentials/generate-ice-servers`, {
      method: "POST",
      headers: { Authorization: `Bearer ${env.TURN_KEY_API_TOKEN}`, "Content-Type": "application/json" },
      body: JSON.stringify({ ttl: TURN_TTL_S }),
      signal: AbortSignal.timeout(3000),
    });
    const usable = response.ok ? usableIceServers((await response.json()).iceServers) : [];
    return usable.length > 0 ? usable : stun;
  } catch {
    // Most pairs connect without a relay.
    return stun;
  }
}

/** Accepts the socket only to report `code` to the client. */
function refuse(code) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  server.close(code);
  return new Response(null, { status: 101, webSocket: client });
}

export class Room extends DurableObject {
  async fetch(request) {
    const role = request.headers.get("X-Role");
    const hosts = this.ctx.getWebSockets("host");
    if (role === "host") {
      if (hosts.length > 0 || (await this.ctx.storage.getAlarm()) !== null) return new Response(null, { status: 409 });
      await this.ctx.storage.setAlarm(Date.now() + (this.env.ROOM_TTL_MS ?? ROOM_TTL_MS));
    } else {
      if (hosts.length === 0) return refuse(CLOSE.NO_ROOM);
      if (this.ctx.getWebSockets("guest").length > 0) return refuse(CLOSE.ROOM_BUSY);
    }
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server, [role]);
    server.serializeAttachment({ role, messages: 0 });
    if (role === "host") {
      server.send(JSON.stringify({ t: "room", code: request.headers.get("X-Code") }));
    } else {
      const peer = JSON.stringify({ t: "peer", ice: await iceServers(this.env) });
      for (const socket of this.ctx.getWebSockets()) socket.send(peer);
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(socket, raw) {
    const state = socket.deserializeAttachment();
    const peers = this.ctx.getWebSockets(state.role === "host" ? "guest" : "host");
    const message = cleanMessage(raw, state.role);
    state.messages += 1;
    if (message === null || peers.length === 0 || state.messages > MAX_MESSAGES) {
      await this.end(CLOSE.BAD_MESSAGE);
      return;
    }
    socket.serializeAttachment(state);
    for (const peer of peers) peer.send(message);
  }

  async webSocketClose() {
    await this.end(CLOSE.PEER_LEFT);
  }

  async webSocketError() {
    await this.end(CLOSE.PEER_LEFT);
  }

  async alarm() {
    await this.end(CLOSE.EXPIRED);
  }

  /** A room is used once: whoever leaves ends it for both. */
  async end(code) {
    for (const socket of this.ctx.getWebSockets()) {
      try {
        socket.close(code);
      } catch {
        // Already closing.
      }
    }
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const [, version, action, code = ""] = url.pathname.split("/");
    if (!/^v\d+$/.test(version) || !["host", "join"].includes(action)) return new Response(null, { status: 404 });
    if (request.headers.get("Upgrade") !== "websocket") return new Response(null, { status: 426 });
    // Games send no Origin; web pages always do and have no business here.
    if (request.headers.has("Origin")) return new Response(null, { status: 403 });
    if (version !== `v${PROTOCOL}`) return refuse(CLOSE.OLD_CLIENT);

    // The address is only a counter key inside Cloudflare's limiter; it is neither stored nor logged here.
    const address = request.headers.get("CF-Connecting-IP") ?? "local";
    const limiter = action === "host" ? env.HOST_LIMIT : env.JOIN_LIMIT;
    if (!(await limiter.limit({ key: address })).success) return refuse(CLOSE.RATE);

    if (action === "join") {
      if (!isCode(code)) return refuse(CLOSE.NO_ROOM);
      return room(env, code, "guest");
    }
    for (let attempt = 0; attempt < CODE_ATTEMPTS; attempt += 1) {
      const response = await room(env, randomCode(), "host");
      if (response.status !== 409) return response;
    }
    return refuse(CLOSE.ROOM_BUSY);
  },
};

function room(env, code, role) {
  const headers = { Upgrade: "websocket", "X-Role": role, "X-Code": code };
  return env.ROOMS.get(env.ROOMS.idFromName(code)).fetch("https://room/", { headers });
}
