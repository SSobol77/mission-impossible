# Signalling service for internet duels

A Cloudflare Worker that brings two games together by room code (`docs/12-multiplayer.md` §2.2). It relays a
few short messages until the games are connected to each other; the duel itself never passes through it.
One room is one Durable Object: two sockets, one guest, one use, 10 minutes at most. Nothing but the expiry
time is stored, and request logs are off.

| File | Content |
|------|---------|
| `src/worker.js` | Routes, rate limits, rooms, optional TURN credentials |
| `src/protocol.js` | Limits, room codes, message checks, close codes |
| `wrangler.toml` | Deployment: Durable Object, rate limits, STUN address |
| `local.js` | The same service on this computer, for tests and `tools/duel_probe.py --internet` |
| `test/` | Tests in the local Workers runtime |

```bash
cd server/signal
npm ci && npm test
node local.js 8787        # prints: signal ready ws://127.0.0.1:8787
```

A debug build of the game uses another service with `SKY_CLANS_SIGNAL_URL=ws://127.0.0.1:8787`.

Deployed 2026-12-23 at `sky-clans-signal.glaeron.workers.dev`. After a change here, only steps 1, 3 and 4 are
needed again. The steps below are for a new account.

The address keeps the former working title after the rename to Skies of Clans (owner decision 2026-12-24): it is
built into installed versions, so another address would cut them off from Internet play.

## Deploy (owner, about 10 minutes)

Needs a Cloudflare account (free plan) and Node.js 22 or newer.

1. `cd server/signal && npm ci`
2. Optional: `export WRANGLER_SEND_METRICS=false` turns off the usage statistics of the tool.
3. `npx wrangler login` opens the browser; allow access to the account.
4. `npx wrangler deploy`. The first time it asks for a `workers.dev` subdomain; any free name will do. It is
   visible in the address, so do not use a private name.
5. The last lines show the address, for example `https://sky-clans-signal.<subdomain>.workers.dev`.
   Check it: `curl -i https://sky-clans-signal.<subdomain>.workers.dev/v1/host` answers `426`.
6. Put the address into `project.godot`, with `wss://` instead of `https://`:

   ```ini
   [sky_clans]

   network/signal_url="wss://sky-clans-signal.<subdomain>.workers.dev"
   ```

   While the setting is empty, the Internet button in the game is inactive.
7. The store texts (`docs/store/listing-en.md`, `listing-pl.md`, the Flatpak metainfo) name internet duels: without
   a service, take that out.

The address becomes part of every released build. Moving to an own domain later needs the old address to stay
up until players have updated.

### Relay for difficult networks (optional)

Some pairs of networks do not allow a direct connection. Cloudflare's TURN service can relay those duels. It is
free up to 1,000 GB a month, then $0.05 per GB (checked 2026-12-23); a duel uses about 1 MB per minute, both
directions together. Decision and numbers: ADR-012 in `docs/02-tech-stack.md`.

1. Cloudflare dashboard → Realtime → TURN Server → Create. Copy the key ID and the API token.
2. `npx wrangler secret put TURN_KEY_ID`, then `npx wrangler secret put TURN_KEY_API_TOKEN`; paste each value
   when asked. Never put them into a file or a chat.

The service then hands each pair credentials that end after 2 hours. Remove the relay with
`npx wrangler secret delete TURN_KEY_ID`.

### Limits and cost

The free Workers plan allows 100,000 Durable Object requests a day. A duel needs fewer than 100, because the
games leave the room as soon as they are connected. When the limit is reached, new rooms fail until midnight
UTC; running duels are not affected.

Take the service down: `npx wrangler delete`. Wi-Fi play does not need it.
