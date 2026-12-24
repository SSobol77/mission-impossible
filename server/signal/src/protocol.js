// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
/** Limits, codes and message checks of the signalling protocol; described in worker.js. */

export const PROTOCOL = "1";
export const CODE_LENGTH = 6;
/** Crockford base 32, the key grid of the game (LanAddress.ALPHABET). */
export const ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
export const ROOM_TTL_MS = 10 * 60 * 1000;
export const MAX_MESSAGE_BYTES = 4096;
export const MAX_MESSAGES = 64;
export const CLOSE = Object.freeze({
  DONE: 4000,
  BAD_MESSAGE: 4400,
  NO_ROOM: 4404,
  EXPIRED: 4408,
  ROOM_BUSY: 4409,
  PEER_LEFT: 4410,
  OLD_CLIENT: 4426,
  RATE: 4429,
});

export function randomCode() {
  // 32 characters: the low five bits of a random byte are unbiased.
  const bytes = crypto.getRandomValues(new Uint8Array(CODE_LENGTH));
  return Array.from(bytes, (byte) => ALPHABET[byte & 31]).join("");
}

export function isCode(text) {
  return text.length === CODE_LENGTH && [...text].every((character) => ALPHABET.includes(character));
}

/** Copy of a client message with the allowed fields only, or null. */
export function cleanMessage(raw, role) {
  if (typeof raw !== "string" || new TextEncoder().encode(raw).length > MAX_MESSAGE_BYTES) return null;
  let message;
  try {
    message = JSON.parse(raw);
  } catch {
    return null;
  }
  if (message === null || typeof message !== "object") return null;
  const { t, type, sdp, mid, cand } = message;
  if (t === "sdp" && type === (role === "host" ? "offer" : "answer") && typeof sdp === "string") {
    return JSON.stringify({ t, type, sdp });
  }
  if (t === "ice" && typeof mid === "string" && typeof cand === "string") {
    return JSON.stringify({ t, mid, cand });
  }
  return null;
}

/** The game's WebRTC library speaks STUN and TURN over UDP only. */
export function usableIceServers(servers) {
  const out = [];
  for (const { urls, username, credential } of servers) {
    const usable = [urls].flat().filter((url) => /^stun:[^?]+:3478$/.test(url) || /^turn:[^?]+:3478\?transport=udp$/.test(url));
    if (usable.length > 0) out.push(username ? { urls: usable, username, credential } : { urls: usable });
  }
  return out;
}
