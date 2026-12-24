// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
/**
 * The service on this computer, for tests and tools/duel_probe.py --internet:
 *   node local.js [port]     prints "signal ready ws://127.0.0.1:<port>"
 */
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { convertV4MiniflareOptions, Miniflare } from "miniflare";

const SOURCES = fileURLToPath(new URL("src", import.meta.url));

export async function startLocal({ port = 0, hostLimit = 1000, joinLimit = 1000, bindings = {} } = {}) {
  const miniflare = new Miniflare(convertV4MiniflareOptions({
    host: "127.0.0.1",
    port,
    modulesRoot: SOURCES,
    modules: ["worker.js", "protocol.js"].map((name) => ({ type: "ESModule", path: join(SOURCES, name) })),
    compatibilityDate: "2026-12-01",
    durableObjects: { ROOMS: { className: "Room", useSQLite: true } },
    ratelimits: {
      HOST_LIMIT: { namespace_id: "1", simple: { limit: hostLimit, period: 60 } },
      JOIN_LIMIT: { namespace_id: "2", simple: { limit: joinLimit, period: 60 } },
    },
    unsafeInspectDurableObjects: true,
    bindings: { STUN_URL: "", ...bindings },
  }));
  const url = await miniflare.ready;
  return { miniflare, url: `ws://127.0.0.1:${url.port}` };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { url } = await startLocal({ port: Number(process.argv[2] ?? 0) });
  console.log(`signal ready ${url}`);
}
