// Verify this project's local HTTP and TLS endpoints before opening the game.
import { readFileSync } from "node:fs";
import { get } from "node:https";
import { checkServerIdentity } from "node:tls";

async function check() {
  const info = await fetch("http://127.0.0.1:3081/api/info", { signal: AbortSignal.timeout(1200) });
  const { app, preferredLanAddress, websocket } = await info.json();
  if (app !== "red-light-runner" || websocket !== "wss") return false;
  const ca = readFileSync(new URL("../certs/red-light-runner-ca.pem", import.meta.url));
  return new Promise((resolve) => {
    const request = get("https://127.0.0.1:3444/api/info", { ca }, (response) => {
      const cert = response.socket.getPeerCertificate();
      response.resume();
      resolve(response.statusCode === 200 &&
        (!preferredLanAddress || !checkServerIdentity(preferredLanAddress, cert)));
    });
    request.setTimeout(1200, () => request.destroy());
    request.on("error", () => resolve(false));
  });
}

process.exitCode = await check().catch(() => false) ? 0 : 1;
