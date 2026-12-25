// One ephemeral relay per hosting session. The game owns the marker file.
import fs from "node:fs";
import { spawn } from "node:child_process";
import dgram from "node:dgram";
import { networkInterfaces } from "node:os";
import { startRelayServer } from "./server.mjs";

const [mode, marker, parent] = process.argv.slice(2);
if (!marker || !parent || !["wifi", "internet"].includes(mode)) process.exit(1);
let tunnel;
function finish() {
  tunnel?.kill();
  process.exit();
}
process.on("SIGTERM", finish);
process.on("SIGINT", finish);
setInterval(() => {
  if (!fs.existsSync(marker)) finish();
  try { process.kill(Number(parent), 0); } catch { finish(); }
}, 750);
function report(state) {
  if (!fs.existsSync(marker)) finish();
  fs.writeFileSync(marker + ".tmp", JSON.stringify(state), { mode: 0o600 });
  fs.renameSync(marker + ".tmp", marker);
}
function fail(error) {
  report({ error });
  finish();
}

const wifi = mode === "wifi";
const { port, rooms } = await startRelayServer(0, wifi ? "0.0.0.0" : "127.0.0.1");
const local = "127.0.0.1:" + port;
if (wifi) {
  const entries = Object.entries(networkInterfaces()).filter(([name]) => /^en\d+$/.test(name));
  const ip = entries.flatMap(([, ips]) => ips).find(i => !i.internal && i.family === "IPv4")?.address;
  if (!ip) fail("wifi");
  const udp = dgram.createSocket("udp4");
  udp.on("error", () => {}); // Manual invitations still work on isolated networks.
  udp.bind(0, ip, () => {
    udp.setBroadcast(true);
    setInterval(() => {
      for (const r of rooms.values()) {
        if (!r.isPublic || r.members.size >= 4 || !r.members.get(r.hostId)?.send) continue;
        const data = { app: "DD07", port, code: r.code, host: r.members.get(r.hostId).callsign, count: r.members.size };
        udp.send(Buffer.from(JSON.stringify(data)), 37877, "255.255.255.255");
      }
    }, 1400);
  });
  report({ address: "ws://" + ip + ":" + port, local: "ws://" + local });
} else {
  tunnel = spawn("cloudflared", ["tunnel", "--no-autoupdate", "--protocol", "http2", "--url", "http://" + local],
    { stdio: ["ignore", "ignore", "pipe"] });
  tunnel.on("error", () => fail("cloudflared"));
  tunnel.on("exit", () => fail("tunnel"));
  let url, readyAfter;
  tunnel.stderr.on("data", chunk => {
    if (url) return;
    url = chunk.toString().match(/https:\/\/[a-z0-9-]+\.trycloudflare\.com/)?.[0];
    if (url) readyAfter = Date.now() + 10000;
  });
  const deadline = Date.now() + 95000;
  // Allow the new record to propagate before the first lookup caches NXDOMAIN.
  while (Date.now() < deadline) {
    await new Promise(resolve => setTimeout(resolve, 1100));
    if (!url || Date.now() < readyAfter) continue;
    try {
      const check = await fetch(url + "/health", { signal: AbortSignal.timeout(3200) });
      if ((await check.json()).service !== "dead-decibel-relay") continue;
      report({ address: url.replace("https:", "wss:"), local: "ws://" + local });
      break;
    } catch { /* DNS propagation */ }
  }
  if (Date.now() >= deadline && !JSON.parse(fs.readFileSync(marker)).address) fail("tunnel");
}
