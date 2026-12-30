const elements = {
  connection: document.querySelector("#dashboard-connection"),
  connectionLabel: document.querySelector("#dashboard-connection-label"),
  title: document.querySelector("#dashboard-title"),
  description: document.querySelector("#dashboard-description"),
  stateCode: document.querySelector("#dashboard-state-code"),
  stateValue: document.querySelector("#dashboard-state-value"),
  stateHint: document.querySelector("#dashboard-state-hint"),
  confidence: document.querySelector("#dashboard-confidence"),
  confidenceBar: document.querySelector("#dashboard-confidence-bar"),
  cadence: document.querySelector("#dashboard-cadence"),
  still: document.querySelector("#dashboard-still"),
  stopReason: document.querySelector("#dashboard-stop-reason"),
  phoneUrl: document.querySelector("#phone-url"),
  qrFrame: document.querySelector("#dashboard-qr-frame"),
  qr: document.querySelector("#dashboard-qr"),
  openPhone: document.querySelector("#open-phone"),
  openSetup: document.querySelector("#open-setup"),
  copyPhone: document.querySelector("#copy-phone"),
  phoneCount: document.querySelector("#phone-count"),
  lastPacket: document.querySelector("#last-packet"),
  lanInterface: document.querySelector("#lan-interface"),
  caFingerprint: document.querySelector("#ca-fingerprint"),
  liveIndicator: document.querySelector("#live-indicator"),
  toast: document.querySelector("#toast"),
};

const state = {
  socket: null,
  reconnectTimer: null,
  reconnectDelay: 500,
  helloRole: null,
  phoneUrl: "",
  latestTelemetryAt: 0,
  phoneConnected: false,
  runCandidateAt: 0,
  effectiveRunning: false,
};
const RUN_CONFIRM_MS = 120;

let toastTimer = null;

function setConnection(label, status) {
  elements.connection.dataset.state = status;
  elements.connectionLabel.textContent = label;
}

function showToast(message) {
  clearTimeout(toastTimer);
  elements.toast.textContent = message;
  elements.toast.hidden = false;
  toastTimer = setTimeout(() => {
    elements.toast.hidden = true;
  }, 2200);
}

async function loadInfo() {
  try {
    const response = await fetch("/api/info", { cache: "no-store" });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const info = await response.json();
    state.phoneUrl = info.phoneUrl || "";
    if (info.phoneUrl) {
      elements.phoneUrl.textContent = info.phoneUrl;
      elements.openPhone.href = info.phoneUrl;
      elements.openSetup.href = info.setupUrl || "/setup.html";
      elements.openPhone.classList.remove("is-disabled");
      elements.qrFrame.classList.remove("is-unavailable");
      elements.qr.src = `/api/qr.svg?target=setup&t=${Date.now()}`;
      elements.qr.alt = "手机扫描进入证书设置页";
    } else {
      elements.phoneUrl.textContent = "WLAN 未取得可用 IPv4，请让电脑重新连接 Wi-Fi";
      elements.openPhone.href = "/phone.html";
      elements.openSetup.href = "/setup.html";
      elements.openPhone.classList.add("is-disabled");
      elements.qrFrame.classList.add("is-unavailable");
      elements.qr.removeAttribute("src");
      elements.qr.alt = "当前没有可用的局域网地址";
    }
    elements.lanInterface.textContent = info.preferredInterface || "未取得 WLAN IPv4";
    elements.caFingerprint.textContent = info.caCertificateFingerprint || "不可用";
  } catch (error) {
    elements.phoneUrl.textContent = `局域网信息获取失败：${error.message}`;
  }
}

function connectSocket() {
  clearTimeout(state.reconnectTimer);
  setConnection("WSS 正在连接", "warn");
  const socket = new WebSocket(`wss://${window.location.host}/ws`);
  state.socket = socket;
  state.helloRole = null;

  socket.addEventListener("open", () => {
    state.reconnectDelay = 500;
    setConnection("WSS 已连接", "ok");
    socket.send(JSON.stringify({
      type: "hello",
      role: "dashboard",
      name: "动作联调台",
    }));
  });

  socket.addEventListener("message", (event) => {
    let message;
    try {
      message = JSON.parse(event.data);
    } catch {
      return;
    }
    handleMessage(message);
  });

  socket.addEventListener("close", () => {
    if (state.socket !== socket) return;
    state.helloRole = null;
    state.phoneConnected = false;
    elements.phoneCount.textContent = "0";
    elements.liveIndicator.textContent = "服务断开";
    elements.liveIndicator.dataset.state = "error";
    setConnection("WSS 已断开", "error");
    state.reconnectTimer = setTimeout(connectSocket, state.reconnectDelay);
    state.reconnectDelay = Math.min(state.reconnectDelay * 1.7, 5000);
  });

  socket.addEventListener("error", () => {
    setConnection("连接异常", "error");
  });
}

function handleMessage(message) {
  if (message.type === "hello-ack") {
    state.helloRole = message.role;
  } else if (message.type === "run-telemetry") {
    state.latestTelemetryAt = Date.now();
    state.phoneConnected = true;
    renderTelemetry(withRunConfirmation(message));
  } else if (message.type === "controller-offline" || message.type === "phone-offline") {
    state.phoneConnected = false;
    state.runCandidateAt = 0;
    state.effectiveRunning = false;
    renderOffline(message.reason);
  } else if (message.type === "hub-state") {
    elements.phoneCount.textContent = String(message.phones ?? 0);
    state.phoneConnected = Boolean(message.phoneConnected);
    elements.liveIndicator.textContent = state.phoneConnected ? "实时" : "等待手机";
    elements.liveIndicator.dataset.state = state.phoneConnected ? "ok" : "warn";
  }
}

function withRunConfirmation(telemetry) {
  if (!telemetry.running) {
    state.runCandidateAt = 0;
    state.effectiveRunning = false;
    return telemetry;
  }
  if (state.effectiveRunning) {
    return telemetry;
  }

  const now = Date.now();
  if (state.runCandidateAt === 0) {
    state.runCandidateAt = now;
  }
  if (now - state.runCandidateAt >= RUN_CONFIRM_MS) {
    state.effectiveRunning = true;
    return telemetry;
  }
  return {
    ...telemetry,
    running: false,
    state: "stopped",
  };
}

function renderTelemetry(telemetry) {
  const stateInfo = getStateContent(telemetry.state, telemetry.running);
  document.body.dataset.runState = telemetry.state;
  elements.stateCode.textContent = stateInfo.code;
  elements.stateValue.textContent = stateInfo.title;
  elements.stateHint.textContent = stateInfo.description;
  elements.title.textContent = stateInfo.title;
  elements.description.textContent = stateInfo.longDescription;

  const percentage = Math.round((telemetry.confidence || 0) * 100);
  elements.confidence.textContent = `${percentage}%`;
  elements.confidenceBar.value = percentage;
  elements.confidenceBar.textContent = `${percentage}%`;
  elements.cadence.innerHTML = `${(telemetry.cadenceHz || 0).toFixed(2)} <small>Hz</small>`;
  elements.still.textContent = telemetry.stillForMs > 0
    ? `${Math.round(telemetry.stillForMs)} ms`
    : "--";
  elements.stopReason.textContent = stopReasonText(telemetry.stopReason, telemetry.state);
  elements.lastPacket.textContent = "刚刚";
  elements.liveIndicator.textContent = telemetry.running ? "实时 · 有动作" : "实时 · 无动作";
  elements.liveIndicator.dataset.state = "ok";
}

function renderOffline(reason = "手机已断开") {
  document.body.dataset.runState = "stopped";
  elements.stateCode.textContent = "STUNNED";
  elements.stateValue.textContent = "倒地眩晕";
  elements.stateHint.textContent = `${reason}。该状态当前分配给掉线，角色停止前进。`;
  elements.title.textContent = "玩家倒地眩晕";
  elements.description.textContent = "手机网页断开后进入倒地眩晕。请保持同一 WLAN 并重新打开检测页；若本局仍在进行，重连后可恢复行动。";
  elements.confidence.textContent = "0%";
  elements.confidenceBar.value = 0;
  elements.cadence.innerHTML = "0.00 <small>Hz</small>";
  elements.still.textContent = "--";
  elements.phoneCount.textContent = "0";
  elements.liveIndicator.textContent = "手机离线";
  elements.liveIndicator.dataset.state = "error";
}

function getStateContent(runState, running) {
  const labels = {
    idle: {
      code: "IDLE",
      title: "等待开跑",
      description: "手机已连接，等待完成校准。",
      longDescription: "手机完成校准后，这里会实时显示“跑步中”或“已停止”。",
    },
    calibrating: {
      code: "CALIBRATING",
      title: "正在校准",
      description: "手机正在学习重力基线，请保持静止。",
      longDescription: "校准期间不要摆臂。校准完成后即可开始持续动作检测。",
    },
    ready: {
      code: "READY",
      title: "校准完成",
      description: "检测器已就绪，等待持续摆臂。",
      longDescription: "手机已建立运动基线。持续前后摆臂约半秒后进入跑步状态。",
    },
    running: {
      code: "RUNNING",
      title: "跑步中",
      description: "检测到持续摆臂，角色应当前进。",
      longDescription: "手机端持续识别到周期性摆臂。红灯亮起时必须立即收住动作。",
    },
    stopped: {
      code: "STOPPED",
      title: "已停止",
      description: "没有检测到持续摆臂，角色应当停下。",
      longDescription: "动作已经停止。再次稳定摆臂即可恢复跑步检测。",
    },
  };
  const info = labels[runState] || labels.idle;
  if (runState === "running" && !running) {
    return labels.stopped;
  }
  return info;
}

function stopReasonText(reason, runState) {
  if (runState !== "stopped") {
    return "连续静止达到阈值后判定停止。";
  }
  const labels = {
    still: "已确认持续静止，停止判定完成。",
    quiet_release: "已失去跑步节奏，宽松停止判定完成。",
    rhythm_lost: "连续未检测到有效跑步节奏，已兜底停止。",
    activity_timeout: "运动周期性消失，已转为停止。",
    forced: "收到外部指令，立即停止。",
    red_light: "红灯急停指令，动作已停止。",
  };
  return labels[reason] || "当前没有持续跑步动作。";
}

async function copyPhoneUrl() {
  const url = state.phoneUrl;
  if (!url) {
    showToast("当前没有可复制的手机地址");
    return;
  }
  try {
    await navigator.clipboard.writeText(url);
    elements.copyPhone.textContent = "已复制";
  } catch {
    showToast(url);
  }
  setTimeout(() => {
    elements.copyPhone.textContent = "复制手机地址";
  }, 1400);
}

setInterval(() => {
  if (!state.phoneConnected) return;
  const age = Date.now() - state.latestTelemetryAt;
  if (age < 2500) {
    elements.lastPacket.textContent = age < 350 ? "刚刚" : `${(age / 1000).toFixed(1)} 秒前`;
    return;
  }
  renderOffline("超过 2.5 秒未收到手机动作数据");
}, 500);

elements.copyPhone.addEventListener("click", copyPhoneUrl);
setInterval(loadInfo, 5000);
loadInfo();
connectSocket();
