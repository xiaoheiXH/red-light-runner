import crypto from "node:crypto";
import fs from "node:fs";
import fsPromises from "node:fs/promises";
import http from "node:http";
import https from "node:https";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import QRCode from "qrcode";
import { WebSocket, WebSocketServer } from "ws";

const APP_DIR = path.dirname(fileURLToPath(import.meta.url));
const PUBLIC_DIR = path.join(APP_DIR, "public");
const CERT_DIR = process.argv[2] === "--portable"
  ? (await import("./portable-certs.mjs")).prepareCertificates(process.argv[3])
  : path.join(APP_DIR, "certs");
const HTTPS_PORT = parsePort(process.env.PORT, 3444);
const HTTP_PORT = parsePort(process.env.HTTP_PORT, 3081);
const HOST = process.env.HOST || "0.0.0.0";
const MAX_WS_MESSAGE_BYTES = 16 * 1024;
const MAX_TELEMETRY_AGE_MS = 2500;

const CERTIFICATE_FILES = {
  key: path.join(CERT_DIR, "server-key.pem"),
  cert: path.join(CERT_DIR, "server-cert.pem"),
  caPem: path.join(CERT_DIR, "red-light-runner-ca.pem"),
  caCer: path.join(CERT_DIR, "red-light-runner-ca.cer"),
};

const tlsOptions = {
  key: requireCertificateFile(CERTIFICATE_FILES.key, "服务器私钥"),
  cert: requireCertificateFile(CERTIFICATE_FILES.cert, "服务器证书"),
  minVersion: "TLSv1.2",
};

const caCertificateData = requireCertificateFile(
  CERTIFICATE_FILES.caPem,
  "本地 CA 证书",
);
const caFingerprint = normalizeFingerprint(
  new crypto.X509Certificate(caCertificateData).fingerprint256,
);

const mimeTypes = new Map([
  [".html", "text/html; charset=utf-8"],
  [".css", "text/css; charset=utf-8"],
  [".js", "text/javascript; charset=utf-8"],
  [".json", "application/json; charset=utf-8"],
  [".svg", "image/svg+xml; charset=utf-8"],
  [".png", "image/png"],
  [".ico", "image/x-icon"],
  [".webmanifest", "application/manifest+json; charset=utf-8"],
]);

const staticAliases = new Map([
  ["/", "/dashboard.html"],
  ["/dashboard", "/dashboard.html"],
  ["/dashboard.html", "/dashboard.html"],
  ["/phone", "/phone.html"],
  ["/phone.html", "/phone.html"],
  ["/setup", "/setup.html"],
  ["/setup.html", "/setup.html"],
]);

// Only the connection guide and its artwork are served before TLS setup.
const setupFiles = new Set([
  "/setup.html", "/setup.js", "/setup.css", "/mobile.css",
  "/game-title.svg", "/race-sky.svg", "/runner-0.png",
]);

const roleClients = {
  phone: new Set(),
  dashboard: new Set(),
  godot: new Set(),
};
const latestTelemetry = new Map();
let sequence = 0;

const wss = new WebSocketServer({
  noServer: true,
  maxPayload: MAX_WS_MESSAGE_BYTES,
  perMessageDeflate: false,
});

const httpsServer = https.createServer(tlsOptions, handleHttpsRequest);
const httpServer = http.createServer(handleBootstrapRequest);

wss.on("connection", (socket, request) => {
  const client = {
    id: crypto.randomUUID(),
    socket,
    remoteAddress: normalizeRemoteAddress(request.socket.remoteAddress),
    role: null,
    phoneId: null,
    phoneName: null,
    connectedAt: Date.now(),
    lastMessageAt: Date.now(),
    isAlive: true,
  };
  socket.redLightRunnerClient = client;

  socket.on("pong", () => {
    client.isAlive = true;
  });

  socket.on("message", (data, isBinary) => {
    if (isBinary) {
      socket.close(1003, "只接受 JSON 文本消息");
      return;
    }
    client.lastMessageAt = Date.now();
    handleSocketMessage(client, data.toString("utf8"));
  });

  socket.on("close", () => {
    removeClient(client);
  });

  socket.on("error", (error) => {
    console.warn(`[WSS] 客户端连接异常 ${client.remoteAddress}: ${error.message}`);
  });

  sendJsonMessage(client, {
    type: "server-hello",
    app: "red-light-runner",
    version: "0.1.0",
    serverTime: Date.now(),
  });
});

const heartbeatTimer = setInterval(() => {
  for (const socket of wss.clients) {
    const client = socket.redLightRunnerClient;
    if (!client || !client.isAlive) {
      socket.terminate();
      continue;
    }
    client.isAlive = false;
    if (socket.readyState === WebSocket.OPEN) {
      socket.ping();
    }
  }
}, 15_000);
heartbeatTimer.unref();

httpsServer.on("upgrade", (request, socket, head) => {
  let requestUrl;
  try {
    requestUrl = new URL(
      request.url ?? "/",
      `https://${request.headers.host ?? "localhost"}`,
    );
  } catch {
    rejectUpgrade(socket, 400, "Bad Request");
    return;
  }

  if (requestUrl.pathname !== "/ws") {
    rejectUpgrade(socket, 404, "WebSocket Endpoint Not Found");
    return;
  }

  const origin = request.headers.origin;
  if (origin && !isSameOrigin(origin, request.headers.host)) {
    rejectUpgrade(socket, 403, "Cross-origin WebSocket Rejected");
    return;
  }

  wss.handleUpgrade(request, socket, head, (webSocket) => {
    wss.emit("connection", webSocket, request);
  });
});

httpsServer.listen(HTTPS_PORT, HOST, () => {
  console.log("");
  console.log("一二三木头人 · 手机动作检测服务");
  console.log(`电脑检测台  https://localhost:${HTTPS_PORT}/dashboard.html`);
  console.log(`手机设置页  http://localhost:${HTTP_PORT}/setup.html`);
  for (const entry of networkAddresses()) {
    console.log(
      `局域网入口  http://${entry.address}:${HTTP_PORT}/setup.html  [${entry.interfaceName}]`,
    );
  }
  console.log(`WSS 通道    wss://<电脑IP>:${HTTPS_PORT}/ws`);
  console.log("");
});

httpServer.listen(HTTP_PORT, HOST, () => {
  console.log(`证书引导 HTTP 服务已监听 ${HOST}:${HTTP_PORT}`);
  console.log("手机首次连接时扫描二维码进入证书引导页。");
  console.log("");
});

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    console.log(`\n收到 ${signal}，正在关闭服务…`);
    clearInterval(heartbeatTimer);
    for (const socket of wss.clients) {
      socket.close(1001, "服务器关闭");
    }
    httpsServer.close();
    httpServer.close(() => process.exit(0));
    setTimeout(() => process.exit(0), 1200).unref();
  });
}

process.on("uncaughtException", (error) => {
  console.error("[未捕获异常]", error);
});

process.on("unhandledRejection", (error) => {
  console.error("[未处理异步错误]", error);
});


async function handleHttpsRequest(request, response) {
  if (!["GET", "HEAD"].includes(request.method ?? "")) {
    sendJson(response, 405, { error: "只支持 GET 和 HEAD" });
    return;
  }

  let requestUrl;
  try {
    requestUrl = new URL(
      request.url ?? "/",
      `https://${request.headers.host ?? "localhost"}`,
    );
  } catch {
    sendJson(response, 400, { error: "无效 URL" });
    return;
  }

  try {
    switch (requestUrl.pathname) {
      case "/healthz":
        sendJson(response, 200, {
          ok: true,
          tls: "https",
          websocket: "wss",
          uptimeSeconds: Math.round(process.uptime()),
        });
        return;
      case "/api/info":
        sendJson(response, 200, buildApiInfo());
        return;
      case "/api/qr.svg":
        await serveQrCode(response, requestUrl.searchParams.get("target"));
        return;
      case "/red-light-runner-ca.cer":
      case "/ca.cer":
        await serveCaCertificate(response, request.method === "HEAD");
        return;
      default:
        await serveStatic(requestUrl.pathname, response, request.method === "HEAD");
    }
  } catch (error) {
    console.error("[HTTPS 请求错误]", error);
    if (!response.headersSent) {
      sendJson(response, 500, { error: "服务器内部错误" });
    } else {
      response.destroy();
    }
  }
}


async function handleBootstrapRequest(request, response) {
  if (!["GET", "HEAD"].includes(request.method ?? "")) {
    sendJson(response, 405, { error: "只支持 GET 和 HEAD" });
    return;
  }

  let requestUrl;
  try {
    requestUrl = new URL(
      request.url ?? "/",
      `http://${request.headers.host ?? "localhost"}`,
    );
  } catch {
    sendJson(response, 400, { error: "无效 URL" });
    return;
  }

  try {
    switch (requestUrl.pathname) {
      case "/healthz":
        sendJson(response, 200, {
          ok: true,
          purpose: "certificate-bootstrap",
          securePhoneUrl: buildApiInfo().phoneUrl,
        });
        return;
      case "/api/info":
        sendJson(response, 200, buildApiInfo());
        return;
      case "/api/qr.svg":
        await serveQrCode(response, requestUrl.searchParams.get("target"));
        return;
      case "/ca.cer":
      case "/red-light-runner-ca.cer":
        await serveCaCertificate(response, request.method === "HEAD");
        return;
      case "/go":
        response.writeHead(302, {
          Location: buildApiInfo().phoneUrl ?? "/setup.html",
          ...securityHeaders("text/html; charset=utf-8"),
        });
        response.end();
        return;
      case "/":
        response.writeHead(302, { Location: "/setup.html" });
        response.end();
        return;
      default:
        if (setupFiles.has(requestUrl.pathname)) {
          await serveStatic(requestUrl.pathname, response, request.method === "HEAD", true);
        } else {
          sendJson(response, 404, { error: "证书引导服务不提供此页面" });
        }
    }
  } catch (error) {
    console.error("[HTTP 证书引导错误]", error);
    if (!response.headersSent) {
      sendJson(response, 500, { error: "服务器内部错误" });
    } else {
      response.destroy();
    }
  }
}


function buildApiInfo() {
  const lan = preferredLanAddress();
  const base = lan ? `https://${lan.address}:${HTTPS_PORT}` : null;
  const setupBase = lan ? `http://${lan.address}:${HTTP_PORT}` : null;
  return {
    app: "red-light-runner",
    version: "0.1.0",
    protocol: "https",
    websocket: "wss",
    ports: { https: HTTPS_PORT, setupHttp: HTTP_PORT },
    preferredLanAddress: lan?.address ?? null,
    preferredInterface: lan?.interfaceName ?? null,
    localAddresses: networkAddresses(),
    dashboardUrl: base ? `${base}/dashboard.html` : null,
    phoneUrl: base ? `${base}/phone.html` : null,
    setupUrl: setupBase ? `${setupBase}/setup.html` : null,
    caCertificateUrl: setupBase ? `${setupBase}/ca.cer` : null,
    websocketUrl: base ? `wss://${lan.address}:${HTTPS_PORT}/ws` : null,
    caCertificateFingerprint: caFingerprint,
    connected: {
      phones: roleClients.phone.size,
      dashboards: roleClients.dashboard.size,
      godotClients: roleClients.godot.size,
    },
    latestTelemetryAgeMs: latestTelemetryAgeMs(),
  };
}


function networkAddresses() {
  const entries = [];
  for (const [interfaceName, addresses] of Object.entries(os.networkInterfaces())) {
    for (const entry of addresses ?? []) {
      if (entry.family !== "IPv4" || entry.internal) {
        continue;
      }
      if (entry.address.startsWith("169.254.")) {
        continue;
      }
      entries.push({
        interfaceName,
        address: entry.address,
        score: scoreNetworkEntry(interfaceName, entry.address),
      });
    }
  }
  return entries
    .filter((entry) => entry.score >= 0)
    .sort((a, b) => b.score - a.score || a.interfaceName.localeCompare(b.interfaceName))
    .map(({ score: _score, ...entry }) => entry);
}


function preferredLanAddress() {
  return networkAddresses()[0] ?? null;
}


function scoreNetworkEntry(interfaceName, address) {
  const name = interfaceName.toLowerCase();
  let score = 0;
  if (/vpn|radmin|vethernet|virtual|vmware|virtualbox|docker|loopback|bluetooth|蓝牙/.test(name)) {
    score -= 200;
  }
  if (/wlan|wi-?fi|wireless|无线/.test(name)) {
    score += 120;
  } else if (/ethernet|以太网|本地连接/.test(name)) {
    score += 60;
  }
  if (/^10\./.test(address) || /^192\.168\./.test(address)) {
    score += 30;
  } else if (/^172\.(1[6-9]|2\d|3[01])\./.test(address)) {
    score += 24;
  } else if (/^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./.test(address)) {
    score += 8;
  } else if (!/^(127\.|169\.254\.)/.test(address)) {
    score += 4;
  }
  return score;
}


function handleSocketMessage(client, text) {
  let message;
  try {
    message = JSON.parse(text);
  } catch {
    sendJsonMessage(client, { type: "error", message: "消息不是有效 JSON" });
    return;
  }
  if (!message || typeof message !== "object" || Array.isArray(message)) {
    sendJsonMessage(client, { type: "error", message: "消息必须是 JSON 对象" });
    return;
  }

  if (message.type === "hello") {
    registerClient(client, message);
    return;
  }

  if (!client.role) {
    sendJsonMessage(client, { type: "error", message: "请先发送 hello 声明连接角色" });
    return;
  }

  switch (message.type) {
    case "item-use":
      if (client.role !== "phone" || !Number.isSafeInteger(message.serial)) return;
      broadcastToRoles({
        type: "item-use", phoneId: client.phoneId, serial: message.serial,
        target: [1, 2, 3, 4].includes(message.target) ? message.target : 0,
      }, ["godot"]);
      return;
    case "item-state": {
      if (client.role !== "godot") return;
      const targets = Array.isArray(message.targets)
        ? message.targets.slice(0, 4).filter(t => [1, 2, 3, 4].includes(t?.lane))
            .map(t => ({ lane: t.lane, name: sanitizeText(t.name, 20) }))
        : [];
      const packet = {
        type: "item-state", serial: Number.isSafeInteger(message.serial) ? message.serial : 0,
        item: sanitizeToken(message.item, 24), uses: clampNumber(message.uses, 0, 3),
        status: sanitizeText(message.status, 80), enabled: message.enabled === true,
        red: message.red === true, protected: message.protected === true, targets,
        track: [1, 2, 3, 4].includes(message.track) ? message.track : 0,
        trip: message.trip === true, returning: message.returning === true,
      };
      for (const phone of roleClients.phone) {
        if (phone.phoneId === message.phoneId) sendJsonMessage(phone, packet);
      }
      return;
    }
    case "run-telemetry":
      if (client.role !== "phone") {
        sendJsonMessage(client, { type: "error", message: "只有 phone 可发送动作数据" });
        return;
      }
      relayTelemetry(client, message);
      return;
    case "player-ready":
      if (client.role !== "phone") {
        sendJsonMessage(client, { type: "error", message: "只有 phone 可发送准备状态" });
        return;
      }
      relayPlayerReady(client, message);
      return;
    case "lobby-state":
    case "lobby-full":
    case "match-start":
    case "match-end":
      if (client.role !== "godot") {
        sendJsonMessage(client, { type: "error", message: "只有 godot 可发送比赛大厅状态" });
        return;
      }
      relayGameState(message);
      return;
    case "ping":
      sendJsonMessage(client, { type: "pong", serverTime: Date.now() });
      return;
    default:
      sendJsonMessage(client, {
        type: "error",
        message: `不支持的消息类型：${String(message.type).slice(0, 48)}`,
      });
  }
}


function relayPlayerReady(client, message) {
  const payload = {
    type: "player-ready",
    phoneId: client.phoneId ?? client.id,
    phoneName: client.phoneName ?? "手机",
    ready: message.ready === true,
    sentAt: clampNumber(message.sentAt, 0, 9_999_999_999_999),
    serverTime: Date.now(),
  };
  broadcastToRoles(payload, ["godot", "dashboard"]);
}


function relayGameState(message) {
  let payload;
  if (message.type === "lobby-state") {
    const players = Array.isArray(message.players)
      ? message.players.slice(0, 4).map((player) => ({
          phoneId: sanitizeToken(player?.phoneId, 64),
          lane: Math.round(clampNumber(player?.lane, 1, 4)),
          name: sanitizeText(player?.name, 80) || "玩家",
          color: sanitizeColor(player?.color),
          ready: player?.ready === true,
          connected: player?.connected === true,
          stunned: player?.stunned === true,
          status: sanitizeText(player?.status, 80),
        }))
      : [];
    payload = {
      type: "lobby-state",
      matchStarted: message.matchStarted === true,
      matchFinished: message.matchFinished === true,
      players,
      serverTime: Date.now(),
    };
  } else if (message.type === "match-end") {
    const rankings = Array.isArray(message.rankings)
      ? message.rankings.slice(0, 4).map((entry) => ({
          rank: Math.round(clampNumber(entry?.rank, 1, 4)),
          lane: Math.round(clampNumber(entry?.lane, 1, 4)),
          phoneId: sanitizeToken(entry?.phoneId, 64),
          name: sanitizeText(entry?.name, 80) || "玩家",
          status: sanitizeText(entry?.status, 80),
          progress: clampNumber(entry?.progress, 0, 1),
        }))
      : [];
    payload = {
      type: "match-end",
      winnerLane: Math.round(clampNumber(message.winnerLane, 0, 4)),
      rankings,
      serverTime: Date.now(),
    };
  } else {
    payload = {
      type: message.type,
      phoneId: sanitizeToken(message.phoneId, 64),
      serverTime: Date.now(),
    };
  }
  broadcastToRoles(payload, ["phone", "dashboard"]);
}


function registerClient(client, message) {
  if (client.role) {
    sendJsonMessage(client, { type: "error", message: "连接角色不可重复声明" });
    return;
  }

  const role = String(message.role ?? "");
  if (!Object.hasOwn(roleClients, role)) {
    sendJsonMessage(client, { type: "error", message: "role 必须为 phone、dashboard 或 godot" });
    return;
  }

  client.role = role;
  client.phoneId = sanitizeToken(message.phoneId, 64) || client.id;
  client.phoneName = sanitizeText(message.name, 80) || role;
  roleClients[role].add(client);

  sendJsonMessage(client, {
    type: "hello-ack",
    role,
    clientId: client.id,
    serverTime: Date.now(),
  });
  sendCurrentTelemetry(client);
  broadcastHubState();
  console.log(
    `[WSS] ${role} 已连接 ${client.remoteAddress} (${client.id.slice(0, 8)})`,
  );
}


function relayTelemetry(client, message) {
  const state = sanitizeState(message.state);
  const telemetry = {
    type: "run-telemetry",
    phoneId: client.phoneId ?? client.id,
    phoneName: client.phoneName ?? "手机",
    state,
    running: state === "running" && message.running !== false,
    confidence: clampNumber(message.confidence, 0, 1),
    cadenceHz: clampNumber(message.cadenceHz, 0, 5),
    periodicity: clampNumber(message.periodicity, 0, 1),
    motionRms: clampNumber(message.motionRms, 0, 40),
    angularRms: clampNumber(message.angularRms, 0, 720),
    deltaMotionRms: clampNumber(message.deltaMotionRms, 0, 40),
    stillForMs: clampNumber(message.stillForMs, 0, 3_600_000),
    sampleCount: Math.round(clampNumber(message.sampleCount, 0, 100_000)),
    stepCount: Math.round(clampNumber(message.stepCount, 0, 100_000_000)),
    stopReason: sanitizeStopReason(message.stopReason),
    detectedAt: clampNumber(message.detectedAt, 0, 9_999_999_999_999),
    sentAt: clampNumber(message.sentAt, 0, 9_999_999_999_999),
    serverTime: Date.now(),
    sequence: ++sequence,
    connected: true,
  };

  latestTelemetry.set(telemetry.phoneId, {
    telemetry,
    receivedAt: Date.now(),
  });
  broadcastToRoles(telemetry, ["dashboard", "godot"]);
}


function removeClient(client) {
  if (!client.role) {
    return;
  }
  roleClients[client.role]?.delete(client);
  if (client.role === "phone") {
    const phoneId = client.phoneId ?? client.id;
    latestTelemetry.delete(phoneId);
    broadcastToRoles({
      type: "controller-offline",
      phoneId,
      phoneName: client.phoneName ?? "手机",
      state: "stopped",
      running: false,
      confidence: 0,
      cadenceHz: 0,
      stillForMs: 0,
      serverTime: Date.now(),
      reason: "手机连接已断开",
    }, ["dashboard", "godot"]);
    console.log(`[WSS] phone 已断开，已广播停止 (${client.id.slice(0, 8)})`);
  } else {
    console.log(`[WSS] ${client.role} 已断开 (${client.id.slice(0, 8)})`);
  }
  broadcastHubState();
}


function broadcastHubState() {
  const preferred = [...latestTelemetry.values()]
    .sort((a, b) => b.receivedAt - a.receivedAt)[0];
  broadcastToRoles({
    type: "hub-state",
    serverTime: Date.now(),
    phones: roleClients.phone.size,
    dashboards: roleClients.dashboard.size,
    godotClients: roleClients.godot.size,
    latestTelemetryAgeMs: latestTelemetryAgeMs(),
    phoneConnected: roleClients.phone.size > 0,
    latestPhoneId: preferred?.telemetry.phoneId ?? null,
  }, ["phone", "dashboard", "godot"]);
}


function sendCurrentTelemetry(client) {
  for (const entry of latestTelemetry.values()) {
    if (Date.now() - entry.receivedAt <= MAX_TELEMETRY_AGE_MS) {
      sendJsonMessage(client, entry.telemetry);
    }
  }
}


function latestTelemetryAgeMs() {
  let newest = 0;
  for (const entry of latestTelemetry.values()) {
    newest = Math.max(newest, entry.receivedAt);
  }
  return newest === 0 ? null : Math.max(0, Date.now() - newest);
}


function broadcastToRoles(message, roles) {
  for (const role of roles) {
    for (const client of roleClients[role]) {
      sendJsonMessage(client, message);
    }
  }
}


function sendJsonMessage(client, value) {
  if (client.socket.readyState !== WebSocket.OPEN) {
    return;
  }
  const payload = JSON.stringify(value);
  if (Buffer.byteLength(payload, "utf8") > MAX_WS_MESSAGE_BYTES) {
    console.warn(`[WSS] 消息超过 ${MAX_WS_MESSAGE_BYTES} 字节，已丢弃`);
    return;
  }
  client.socket.send(payload);
}


async function serveQrCode(response, requestedTarget) {
  const info = buildApiInfo();
  const target = requestedTarget === "phone" ? info.phoneUrl : info.setupUrl;
  if (!target) {
    sendJson(response, 503, { error: "未检测到可用的局域网 IPv4 地址" });
    return;
  }

  const svg = await QRCode.toString(target, {
    type: "svg",
    errorCorrectionLevel: "M",
    margin: 2,
    width: 320,
    color: {
      dark: "#11151a",
      light: "#f7f3e8",
    },
  });
  const data = Buffer.from(svg, "utf8");
  response.writeHead(200, {
    ...securityHeaders("image/svg+xml; charset=utf-8"),
    "Content-Length": data.length,
  });
  response.end(data);
}


async function serveCaCertificate(response, headOnly) {
  const data = await fsPromises.readFile(CERTIFICATE_FILES.caCer);
  response.writeHead(200, {
    ...securityHeaders("application/x-x509-ca-cert"),
    "Content-Disposition": 'attachment; filename="red-light-runner-ca.cer"',
    "Content-Length": data.length,
  });
  response.end(headOnly ? undefined : data);
}


async function serveStatic(requestPath, response, headOnly, bootstrapOnly = false) {
  let decodedPath;
  try {
    decodedPath = decodeURIComponent(requestPath);
  } catch {
    sendJson(response, 400, { error: "无效 URL" });
    return;
  }

  const resolvedPath = staticAliases.get(decodedPath) ?? decodedPath;
  if (bootstrapOnly && !setupFiles.has(resolvedPath)) {
    sendJson(response, 404, { error: "页面不存在" });
    return;
  }

  const normalizedPath = path.normalize(resolvedPath).replace(/^([/\\])+/, "");
  const absolutePath = path.resolve(PUBLIC_DIR, normalizedPath);
  const publicPrefix = `${path.resolve(PUBLIC_DIR)}${path.sep}`;
  if (!absolutePath.startsWith(publicPrefix)) {
    sendJson(response, 403, { error: "禁止访问" });
    return;
  }

  let data;
  try {
    data = await fsPromises.readFile(absolutePath);
  } catch (error) {
    if (error.code === "ENOENT" || error.code === "EISDIR") {
      sendJson(response, 404, { error: "页面不存在" });
      return;
    }
    throw error;
  }

  const contentType = mimeTypes.get(path.extname(absolutePath).toLowerCase())
    ?? "application/octet-stream";
  response.writeHead(200, {
    ...securityHeaders(contentType),
    "Content-Length": data.length,
  });
  response.end(headOnly ? undefined : data);
}


function securityHeaders(contentType) {
  const headers = {
    "Cache-Control": "no-store, max-age=0",
    "Content-Type": contentType,
    "Cross-Origin-Opener-Policy": "same-origin",
    "Permissions-Policy": "camera=(), microphone=(), geolocation=()",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
  };
  if (contentType.startsWith("text/html")) {
    headers["Content-Security-Policy"] = [
      "default-src 'self'",
      "script-src 'self'",
      "style-src 'self'",
      "img-src 'self' data:",
      "connect-src 'self' wss:",
      "base-uri 'none'",
      "form-action 'none'",
      "frame-ancestors 'none'",
    ].join("; ");
  }
  return headers;
}


function sendJson(response, statusCode, body) {
  const data = Buffer.from(JSON.stringify(body), "utf8");
  response.writeHead(statusCode, {
    ...securityHeaders("application/json; charset=utf-8"),
    "Content-Length": data.length,
  });
  response.end(data);
}


function rejectUpgrade(socket, statusCode, message) {
  const body = Buffer.from(message, "utf8");
  socket.write(
    `HTTP/1.1 ${statusCode} ${message}\r\n`
    + "Connection: close\r\n"
    + "Content-Type: text/plain; charset=utf-8\r\n"
    + `Content-Length: ${body.length}\r\n\r\n`,
  );
  socket.end(body);
}


function isSameOrigin(origin, requestHost) {
  try {
    return new URL(origin).host === requestHost;
  } catch {
    return false;
  }
}


function normalizeRemoteAddress(address) {
  return String(address ?? "").replace(/^::ffff:/, "");
}


function normalizeFingerprint(value) {
  const compact = String(value).replaceAll(":", "").toUpperCase();
  return compact.match(/.{2}/g)?.join(":") ?? compact;
}


function sanitizeState(value) {
  const state = String(value ?? "idle");
  return ["idle", "calibrating", "ready", "running", "stopped"].includes(state)
    ? state
    : "idle";
}


function sanitizeStopReason(value) {
  const reason = String(value ?? "");
  return [
    "still",
    "quiet_release",
    "rhythm_lost",
    "activity_timeout",
    "forced",
    "red_light",
  ].includes(reason)
    ? reason
    : null;
}


function sanitizeText(value, maxLength) {
  if (typeof value !== "string") {
    return "";
  }
  return value.replace(/[\u0000-\u001f\u007f]/g, "").trim().slice(0, maxLength);
}


function sanitizeToken(value, maxLength) {
  if (typeof value !== "string") {
    return "";
  }
  return value.replace(/[^a-zA-Z0-9_-]/g, "").slice(0, maxLength);
}


function sanitizeColor(value) {
  const color = String(value ?? "");
  return /^#[0-9a-fA-F]{6}$/.test(color) ? color.toLowerCase() : "#9ca7b1";
}


function clampNumber(value, minimum, maximum) {
  const numeric = Number(value);
  if (!Number.isFinite(numeric)) {
    return 0;
  }
  return Math.min(maximum, Math.max(minimum, numeric));
}


function parsePort(value, fallback) {
  const parsed = Number.parseInt(value ?? "", 10);
  return Number.isInteger(parsed) && parsed > 0 && parsed <= 65535
    ? parsed
    : fallback;
}


function requireCertificateFile(filePath, label) {
  try {
    return fs.readFileSync(filePath);
  } catch (error) {
    if (error.code === "ENOENT") {
      console.error(`[启动失败] 缺少${label}：${filePath}`);
      console.error("请先运行：powershell -ExecutionPolicy Bypass -File .\\scripts\\setup-cert.ps1");
      process.exit(1);
    }
    throw error;
  }
}
