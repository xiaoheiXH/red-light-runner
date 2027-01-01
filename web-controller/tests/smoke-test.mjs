import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import http from "node:http";
import https from "node:https";
import { WebSocket } from "ws";

const HTTPS_PORT = 4544;
const HTTP_PORT = 4181;
const BASE = `https://127.0.0.1:${HTTPS_PORT}`;
const SETUP_BASE = `http://127.0.0.1:${HTTP_PORT}`;
const WS_URL = `wss://127.0.0.1:${HTTPS_PORT}/ws`;

const server = spawn(process.execPath, ["server.mjs"], {
  cwd: new URL("..", import.meta.url),
  env: {
    ...process.env,
    HOST: "127.0.0.1",
    PORT: String(HTTPS_PORT),
    HTTP_PORT: String(HTTP_PORT),
  },
  stdio: ["ignore", "pipe", "pipe"],
  windowsHide: true,
});

const serverOutput = [];
server.stdout.on("data", (chunk) => serverOutput.push(chunk.toString("utf8")));
server.stderr.on("data", (chunk) => serverOutput.push(chunk.toString("utf8")));

class TestClient {
  constructor(role) {
    this.role = role;
    this.messages = [];
    this.waiters = [];
    this.socket = new WebSocket(WS_URL, { rejectUnauthorized: false });
    this.openPromise = new Promise((resolve, reject) => {
      const timer = setTimeout(
        () => reject(new Error(`${this.role} WebSocket 打开超时`)),
        4000,
      );
      this.socket.once("open", () => {
        clearTimeout(timer);
        resolve();
      });
      this.socket.once("error", (error) => {
        clearTimeout(timer);
        reject(error);
      });
    });
    this.socket.on("message", (data) => {
      let message;
      try {
        message = JSON.parse(data.toString("utf8"));
      } catch {
        return;
      }
      this.messages.push(message);
      this.flushWaiters();
    });
  }

  async ready(extra = {}) {
    await this.openPromise;
    this.socket.send(JSON.stringify({
      type: "hello",
      role: this.role,
      name: `smoke-${this.role}`,
      ...extra,
    }));
    await this.waitFor((message) => message.type === "hello-ack");
  }

  waitFor(predicate, timeoutMs = 4000) {
    const existingIndex = this.messages.findIndex(predicate);
    if (existingIndex >= 0) {
      const [message] = this.messages.splice(existingIndex, 1);
      return Promise.resolve(message);
    }
    return new Promise((resolve, reject) => {
      const waiter = { predicate, resolve, reject };
      waiter.timer = setTimeout(() => {
        this.waiters = this.waiters.filter((entry) => entry !== waiter);
        reject(new Error(`等待 ${this.role} 消息超时`));
      }, timeoutMs);
      this.waiters.push(waiter);
    });
  }

  flushWaiters() {
    for (const waiter of [...this.waiters]) {
      const index = this.messages.findIndex(waiter.predicate);
      if (index < 0) continue;
      const [message] = this.messages.splice(index, 1);
      clearTimeout(waiter.timer);
      this.waiters = this.waiters.filter((entry) => entry !== waiter);
      waiter.resolve(message);
    }
  }

  close() {
    this.socket.close();
  }
}

function get(url, rejectUnauthorized = false) {
  return new Promise((resolve, reject) => {
    const client = url.startsWith("https:") ? https : http;
    const request = client.get(url, { rejectUnauthorized }, (response) => {
      const chunks = [];
      response.on("data", (chunk) => chunks.push(chunk));
      response.on("end", () => {
        resolve({
          status: response.statusCode,
          headers: response.headers,
          body: Buffer.concat(chunks),
        });
      });
    });
    request.setTimeout(4000, () => request.destroy(new Error("HTTP 请求超时")));
    request.on("error", reject);
  });
}

async function waitForServer() {
  const deadline = Date.now() + 10_000;
  let lastError;
  while (Date.now() < deadline) {
    try {
      const response = await get(`${BASE}/healthz`);
      if (response.status === 200) return;
    } catch (error) {
      lastError = error;
    }
    await new Promise((resolve) => setTimeout(resolve, 120));
  }
  throw new Error(`服务启动超时：${lastError?.message ?? "unknown"}`);
}

let dashboard;
let phone;
let godot;

try {
  await waitForServer();

  const health = await get(`${BASE}/healthz`);
  assert.equal(health.status, 200);
  assert.equal(JSON.parse(health.body).tls, "https");

  const infoResponse = await get(`${BASE}/api/info`);
  assert.equal(infoResponse.status, 200);
  const info = JSON.parse(infoResponse.body);
  assert.equal(info.protocol, "https");
  assert.equal(info.websocket, "wss");
  assert.ok(info.caCertificateFingerprint.split(":").length === 32);
  if (info.preferredLanAddress) {
    assert.match(info.phoneUrl, /^https:\/\/\d{1,3}(?:\.\d{1,3}){3}:4544\/phone\.html$/);
    assert.match(info.setupUrl, /^http:\/\/\d{1,3}(?:\.\d{1,3}){3}:4181\/setup\.html$/);
  } else {
    assert.equal(info.phoneUrl, null);
    assert.equal(info.setupUrl, null);
  }

  const [dashboardPage, phonePage, setupPage, qr, ca, bootstrapInfo] = await Promise.all([
    get(`${BASE}/dashboard.html`),
    get(`${BASE}/phone.html`),
    get(`${SETUP_BASE}/setup.html`),
    get(`${BASE}/api/qr.svg`),
    get(`${SETUP_BASE}/ca.cer`),
    get(`${SETUP_BASE}/api/info`),
  ]);
  assert.equal(dashboardPage.status, 200);
  assert.match(dashboardPage.body.toString("utf8"), /动作联调台/);
  assert.equal(phonePage.status, 200);
  assert.match(phonePage.body.toString("utf8"), /校准并开始检测/);
  assert.match(phonePage.body.toString("utf8"), /join-result/);
  assert.match(phonePage.body.toString("utf8"), /P1 连接成功/);
  assert.match(phonePage.body.toString("utf8"), /摆臂示范/);
  assert.match(phonePage.body.toString("utf8"), /calibration-progress/);
  assert.equal(setupPage.status, 200);
  const setupBody = setupPage.body.toString("utf8");
  assert.match(setupBody, /iPhone \/ iPad/);
  assert.match(setupBody, /Android/);
  assert.match(setupBody, /confirm-trust/);
  assert.match(setupBody, /process-result/);
  assert.match(setupBody, /platform-switch/);
  // Verify both the pre-installation guide and the controller can load their
  // artwork through the same origins used by the player.
  const common = ["mobile.css", "race-sky.svg", "game-title.svg", "runner-0.png"];
  for (const [origin, assets] of [
    [SETUP_BASE, [...common, "setup.css", "setup.js"]],
    [BASE, [...common, "phone.css", "phone.js", "item-icons.png", "runner-1.png", "runner-2.png", "runner-3.png"]],
  ]) {
    for (const asset of assets) {
      const response = await get(`${origin}/${asset}`);
      assert.equal(response.status, 200, asset);
      assert.ok(response.body.length > 0, asset);
    }
  }
  if (info.preferredLanAddress) {
    assert.equal(qr.status, 200);
    assert.match(qr.headers["content-type"], /image\/svg\+xml/);
  } else {
    assert.equal(qr.status, 503);
  }
  assert.equal(ca.status, 200);
  assert.equal(JSON.parse(bootstrapInfo.body).phoneUrl, info.phoneUrl);

  dashboard = new TestClient("dashboard");
  phone = new TestClient("phone");
  godot = new TestClient("godot");
  await dashboard.ready();
  await phone.ready({ phoneId: "smoke-phone" });
  await godot.ready();

  phone.socket.send(JSON.stringify({
    type: "run-telemetry",
    state: "running",
    running: true,
    confidence: 0.91,
    cadenceHz: 1.72,
    stillForMs: 0,
    stepCount: 7,
    rawSamples: [1, 2, 3],
  }));

  const telemetry = await dashboard.waitFor((message) => message.type === "run-telemetry");
  assert.equal(telemetry.running, true);
  assert.equal(telemetry.phoneId, "smoke-phone");
  assert.equal(telemetry.confidence, 0.91);
  assert.ok(Math.abs(telemetry.cadenceHz - 1.72) < 0.001);
  assert.equal(Object.hasOwn(telemetry, "rawSamples"), false);

  phone.socket.send(JSON.stringify({
    type: "player-ready",
    ready: true,
    sentAt: Date.now(),
  }));
  const ready = await godot.waitFor((message) => message.type === "player-ready");
  assert.equal(ready.phoneId, "smoke-phone");
  assert.equal(ready.ready, true);

  godot.socket.send(JSON.stringify({
    type: "item-state", phoneId: "smoke-phone", serial: 11, item: "swap",
    status: "准备交换", enabled: true, uses: 1,
    targets: [{ lane: 3, name: "目标" }, { lane: 8, name: "无效" }],
  }));
  const pocket = await phone.waitFor(m => m.type === "item-state");
  assert.deepEqual(pocket.targets, [{ lane: 3, name: "目标" }]);
  assert.equal(pocket.item, "swap");
  phone.socket.send(JSON.stringify({
    type: "item-use", phoneId: "other", serial: pocket.serial, item: "stop", target: 3,
  }));
  const use = await godot.waitFor(m => m.type === "item-use");
  assert.deepEqual(use, { type: "item-use", phoneId: "smoke-phone", serial: 11, target: 3 });

  godot.socket.send(JSON.stringify({
    type: "lobby-state",
    matchStarted: false,
    matchFinished: false,
    players: [{
      phoneId: "smoke-phone",
      lane: 2,
      name: "测试手机",
      color: "#65bfff",
      ready: true,
      connected: true,
      stunned: false,
      status: "已就绪",
    }],
  }));
  const lobbyState = await phone.waitFor((message) => message.type === "lobby-state");
  assert.equal(lobbyState.players[0].lane, 2);
  assert.equal(lobbyState.players[0].color, "#65bfff");
  assert.equal(lobbyState.players[0].ready, true);

  godot.socket.send(JSON.stringify({
    type: "match-end",
    winnerLane: 2,
    rankings: [{
      rank: 1,
      lane: 2,
      phoneId: "smoke-phone",
      name: "测试手机",
      status: "冲线",
      progress: 1,
    }],
  }));
  const matchEnd = await phone.waitFor((message) => message.type === "match-end");
  assert.equal(matchEnd.rankings[0].phoneId, "smoke-phone");

  phone.close();
  const offline = await dashboard.waitFor(
    (message) => message.type === "controller-offline",
  );
  assert.equal(offline.running, false);

  console.log("端到端联调通过：");
  console.log("  HTTPS / 证书引导 / 动态二维码      OK");
  console.log("  phone → dashboard 动作摘要中继     OK");
  console.log("  原始传感器字段过滤                 OK");
  console.log("  手机断开后广播停止                 OK");
  console.log("  phone ↔ godot 大厅与准备状态中继   OK");
  console.log("  道具状态、交换目标与使用者绑定      OK");
  console.log("  比赛名次广播                       OK");
} finally {
  dashboard?.close();
  phone?.close();
  godot?.close();
  server.kill();
  await new Promise((resolve) => {
    const timer = setTimeout(resolve, 1500);
    server.once("exit", () => {
      clearTimeout(timer);
      resolve();
    });
  });
  if (server.exitCode && server.exitCode !== 0) {
    process.stderr.write(serverOutput.join(""));
  }
}
