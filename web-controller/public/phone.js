import { RunningDetector } from "./run-detector.js";

const elements = {
  connection: document.querySelector("#phone-connection"),
  connectionLabel: document.querySelector("#phone-connection-label"),
  playerChip: document.querySelector("#player-chip"),
  playerChipLabel: document.querySelector("#player-chip-label"),
  stateCode: document.querySelector("#state-code"),
  title: document.querySelector("#state-title"),
  description: document.querySelector("#state-description"),
  calibrate: document.querySelector("#calibrate-button"),
  fullscreen: document.querySelector("#fullscreen-button"),
  secureWarning: document.querySelector("#secure-warning"),
  confidence: document.querySelector("#confidence"),
  confidenceBar: document.querySelector("#confidence-bar"),
  cadence: document.querySelector("#cadence"),
  still: document.querySelector("#still"),
  steps: document.querySelector("#steps"),
  signal: document.querySelector("#signal"),
  address: document.querySelector("#local-address"),
  toast: document.querySelector("#toast"),
  joinResult: document.querySelector("#join-result"),
  joinResultLabel: document.querySelector("#join-result-label"),
  runner: document.querySelector("#runner"),
  calibrationProgress: document.querySelector("#calibration-progress"),
  demo: document.querySelector("#arm-demo"),
  demoButton: document.querySelector("#demo-button"),
  closeDemo: document.querySelector("#close-demo"),
};

const detector = new RunningDetector();
const storedPhoneId = localStorage.getItem("red-light-runner-phone-id");
const phoneId = storedPhoneId || crypto.randomUUID().replaceAll("-", "").slice(0, 24);
localStorage.setItem("red-light-runner-phone-id", phoneId);

const state = {
  socket: null,
  reconnectDelay: 500,
  reconnectTimer: null,
  sensorsReady: false,
  calibrating: false,
  wakeLock: null,
  lastReportAt: 0,
  lastSentState: null,
  lastServerMessageAt: 0,
  helloRole: null,
  motionEventCount: 0,
  lastMotionAt: 0,
  motionRateWindowAt: 0,
  motionRateWindowCount: 0,
  sensorRateHz: 0,
  sensorMissing: false,
  phoneReady: false,
  playerLane: 0,
  playerColor: "#9ca7b1",
  matchRunning: false,
  matchEnded: false,
  finalRank: 0,
  roomFull: false,
  linkLost: false,
};

let toastTimer = null;
let joinAnnouncementTimer = null;
const phoneName = resolvePhoneName();

if (!window.isSecureContext) {
  elements.secureWarning.hidden = false;
  elements.calibrate.disabled = true;
}

elements.address.textContent = window.location.host
  ? `LOCAL LAN · ${window.location.host}`
  : "LOCAL LAN · HTTPS";

function resolvePhoneName() {
  const platform = navigator.userAgentData?.platform || navigator.platform || "Mobile";
  return `手机 · ${String(platform).slice(0, 42)}`;
}

function setConnection(label, status) {
  elements.connection.dataset.state = status;
  elements.connectionLabel.textContent = label;
}

function sendPlayerReady(readyValue) {
  if (
    state.socket?.readyState === WebSocket.OPEN
    && state.helloRole === "phone"
  ) {
    state.socket.send(JSON.stringify({
      type: "player-ready",
      ready: readyValue === true,
      sentAt: Date.now(),
    }));
  }
}

function changeReady(readyValue) {
  state.phoneReady = readyValue === true;
  sendPlayerReady(state.phoneReady);
  renderPlayerChip();
}

function handleLobbyState(message) {
  const previousLane = state.playerLane;
  const player = Array.isArray(message.players)
    ? message.players.find((entry) => entry.phoneId === phoneId)
    : null;
  if (!player) {
    dismissJoinNotice();
    state.roomFull = false;
    state.matchRunning = false;
    state.matchEnded = false;
    state.finalRank = 0;
    renderPlayerChip(message.matchStarted ? "等待下一局" : "等待分配赛道", "joined");
    return;
  }

  state.roomFull = false;
  state.playerLane = Number(player.lane) || 0;
  state.playerColor = typeof player.color === "string"
    ? player.color
    : "#9ca7b1";
  state.matchRunning = message.matchStarted === true && message.matchFinished !== true;
  state.matchEnded = message.matchFinished === true;
  if (!state.matchEnded) state.finalRank = 0;
  state.phoneReady = player.ready === true;
  if (state.phoneReady || state.matchRunning || state.matchEnded || previousLane !== state.playerLane) {
    dismissJoinNotice();
  }
  if (previousLane !== state.playerLane && state.playerLane >= 1 && state.playerLane <= 4) {
    elements.runner.src = `/runner-${state.playerLane - 1}.png`;
  }
  renderPlayerChip();
  if (previousLane === 0 && state.playerLane > 0 && !state.phoneReady
      && !state.matchRunning && !state.matchEnded && !state.calibrating) {
    announcePlayerConnection(state.playerLane);
  }
}

function handleMatchEnd(message) {
  dismissJoinNotice();
  state.matchRunning = false;
  state.matchEnded = true;
  const ranking = Array.isArray(message.rankings)
    ? message.rankings.find((entry) => entry.phoneId === phoneId)
    : null;
  state.finalRank = ranking?.rank || 0;
  renderPlayerChip();
}

function renderPlayerChip(labelText = "", stateName = "", color = "") {
  if (color) {
    state.playerColor = color;
  }
  elements.playerChip.style.setProperty("--player-color", state.playerColor);

  if (state.linkLost && state.playerLane > 0) {
    elements.playerChip.dataset.state = "stunned";
    elements.playerChipLabel.textContent = `P${state.playerLane} · 连接中断`;
    return;
  }
  if (labelText) {
    elements.playerChip.dataset.state = stateName || "joined";
    elements.playerChipLabel.textContent = labelText;
    return;
  }
  if (state.roomFull) {
    elements.playerChip.dataset.state = "full";
    elements.playerChipLabel.textContent = "房间已满";
    return;
  }
  if (state.matchEnded) {
    elements.playerChip.dataset.state = "ended";
    elements.playerChipLabel.textContent = state.finalRank
      ? `P${state.playerLane} · 第 ${state.finalRank} 名`
      : "比赛结束";
    return;
  }
  if (!elements.joinResult.hidden) {
    elements.playerChip.dataset.state = "ready";
    elements.playerChipLabel.textContent = `P${state.playerLane} · 连接成功`;
    return;
  }
  if (state.matchRunning) {
    elements.playerChip.dataset.state = "playing";
    elements.playerChipLabel.textContent = `P${state.playerLane} · 比赛中`;
    return;
  }
  if (state.playerLane === 0) {
    elements.playerChip.dataset.state = "joined";
    elements.playerChipLabel.textContent = "等待分配赛道";
    return;
  }
  if (state.calibrating) {
    elements.playerChip.dataset.state = "joined";
    elements.playerChipLabel.textContent = `P${state.playerLane} · 校准中`;
    return;
  }
  elements.playerChip.dataset.state = state.phoneReady ? "ready" : "joined";
  elements.playerChipLabel.textContent = `P${state.playerLane} · ${
    state.phoneReady ? "已就绪" : "等待校准"
  }`;
}

function dismissJoinNotice() {
  clearTimeout(joinAnnouncementTimer);
  elements.joinResult.hidden = true;
}

function announcePlayerConnection(lane) {
  elements.joinResultLabel.textContent = `P${lane} 连接成功`;
  elements.joinResult.hidden = false;
  renderPlayerChip();
  joinAnnouncementTimer = setTimeout(() => {
    dismissJoinNotice();
    renderPlayerChip();
  }, 3800);
}

function showToast(message) {
  clearTimeout(toastTimer);
  elements.toast.textContent = message;
  elements.toast.hidden = false;
  toastTimer = setTimeout(() => {
    elements.toast.hidden = true;
  }, 3000);
}

function connectSocket() {
  if (!window.isSecureContext) return;
  clearTimeout(state.reconnectTimer);
  setConnection("正在连接", "warn");

  const socket = new WebSocket(`wss://${window.location.host}/ws`);
  state.socket = socket;
  state.helloRole = null;

  socket.addEventListener("open", () => {
    state.reconnectDelay = 500;
    state.lastSentState = null;
    setConnection("WSS 已连接", "ok");
    socket.send(JSON.stringify({
      type: "hello",
      role: "phone",
      phoneId,
      name: phoneName,
    }));
  });

  socket.addEventListener("message", (event) => {
    state.lastServerMessageAt = Date.now();
    let message;
    try {
      message = JSON.parse(event.data);
    } catch {
      return;
    }
    if (message.type === "hello-ack") {
      state.linkLost = false;
      state.helloRole = message.role;
      if (state.phoneReady) {
        sendPlayerReady(true);
      }
    } else if (message.type === "hub-state") {
      if (message.phoneConnected) {
        setConnection("实时发送中", "ok");
      }
    } else if (message.type === "lobby-state") {
      handleLobbyState(message);
    } else if (message.type === "match-start") {
      closeDemo();
      dismissJoinNotice();
      state.matchRunning = true;
      state.matchEnded = false;
      state.finalRank = 0;
      renderPlayerChip();
    } else if (message.type === "match-end") {
      handleMatchEnd(message);
    } else if (message.type === "lobby-full" && message.phoneId === phoneId) {
      dismissJoinNotice();
      state.roomFull = true;
      renderPlayerChip("房间已满", "full", "#f5c453");
    }
  });

  socket.addEventListener("close", () => {
    if (state.socket !== socket) return;
    state.helloRole = null;
    state.linkLost = true;
    setConnection("正在重连", "error");
    dismissJoinNotice();
    renderPlayerChip();
    state.reconnectTimer = setTimeout(connectSocket, state.reconnectDelay);
    state.reconnectDelay = Math.min(state.reconnectDelay * 1.7, 5000);
  });

  socket.addEventListener("error", () => {
    setConnection("连接异常", "error");
  });
}

async function enterFullscreen() {
  elements.fullscreen.disabled = true;
  try {
    const requestFullscreen = document.documentElement.requestFullscreen
      || document.documentElement.webkitRequestFullscreen;
    if (requestFullscreen && !document.fullscreenElement) {
      await requestFullscreen.call(document.documentElement, { navigationUI: "hide" });
    }
    if (screen.orientation?.lock) {
      await screen.orientation.lock("landscape");
    }
  } catch {
    showToast("请将手机横过来，并关闭系统竖屏锁定");
  } finally {
    elements.fullscreen.disabled = false;
  }
}

async function requestMotionPermission() {
  if (!window.DeviceMotionEvent) {
    throw new Error("当前浏览器不支持手机动作传感器");
  }
  if (typeof window.DeviceMotionEvent.requestPermission === "function") {
    const permission = await window.DeviceMotionEvent.requestPermission();
    if (permission !== "granted") {
      throw new Error("体感权限已被拒绝，请在浏览器设置中重新允许");
    }
  }
}

async function requestWakeLock() {
  if (!("wakeLock" in navigator)) return;
  try {
    state.wakeLock = await navigator.wakeLock.request("screen");
  } catch {
    // 保持屏幕常亮不可用时，检测仍可继续。
  }
}

async function beginDetection() {
  if (!window.isSecureContext) {
    showToast("必须从可信 HTTPS 页面打开");
    return;
  }

  elements.calibrate.disabled = true;
  changeReady(false);
  const fullscreenAttempt = enterFullscreen();
  try {
    await requestMotionPermission();
    if (!state.sensorsReady) {
      window.addEventListener("devicemotion", onMotion, { passive: true });
      state.sensorsReady = true;
    }
    await requestWakeLock();
    await fullscreenAttempt;

    detector.beginCalibration(performance.now());
    dismissJoinNotice();
    state.calibrating = true;
    renderPlayerChip();
    elements.calibrate.textContent = "正在校准，请保持静止";
    elements.signal.textContent = "启动传感器";
    renderSnapshot(detector.getSnapshot(performance.now()));
  } catch (error) {
    elements.calibrate.disabled = false;
    elements.calibrate.textContent = "重新授权并开始";
    showToast(error instanceof Error ? error.message : String(error));
  }
}

function onMotion(event) {
  state.motionEventCount += 1;
  state.lastMotionAt = performance.now();
  detector.addMotion(event, performance.now());
}

function reportDetection() {
  const now = performance.now();
  const snapshot = detector.analyze(now);

  if (state.calibrating && snapshot.state !== "calibrating") {
    state.calibrating = false;
    elements.calibrate.disabled = false;
    elements.calibrate.textContent = "重新校准";
    changeReady(true);
    if (state.matchRunning) showToast("校准完成，请看电脑信号灯");
  }

  updateSensorStatus(now);
  renderSnapshot(snapshot);
  if (
    state.socket?.readyState === WebSocket.OPEN
    && state.helloRole === "phone"
    && (
      now - state.lastReportAt >= 100
      || snapshot.state !== state.lastSentState
    )
  ) {
    state.lastReportAt = now;
    state.lastSentState = snapshot.state;
    state.socket.send(JSON.stringify({
      type: "run-telemetry",
      state: snapshot.state,
      running: snapshot.running,
      confidence: snapshot.confidence,
      cadenceHz: snapshot.cadenceHz,
      periodicity: snapshot.periodicity,
      motionRms: snapshot.motionRms,
      angularRms: snapshot.angularRms,
      deltaMotionRms: snapshot.deltaMotionRms,
      stillForMs: snapshot.stillForMs,
      sampleCount: snapshot.sampleCount,
      stepCount: snapshot.stepCount,
      stopReason: snapshot.stopReason,
      detectedAt: Date.now(),
      sentAt: Date.now(),
    }));
  }
}

function updateSensorStatus(now) {
  if (!state.sensorsReady) {
    setText(elements.signal, "等待权限");
    return;
  }
  state.sensorMissing = !state.motionEventCount || now - state.lastMotionAt > 750;
  elements.signal.classList.toggle("missing", state.sensorMissing);
  if (state.sensorMissing) {
    setText(elements.signal, "传感器无数据");
    return;
  }

  if (state.motionRateWindowAt === 0) {
    state.motionRateWindowAt = now;
    state.motionRateWindowCount = state.motionEventCount;
    elements.signal.textContent = "采集中";
    return;
  }
  const elapsed = now - state.motionRateWindowAt;
  if (elapsed >= 1000) {
    const events = state.motionEventCount - state.motionRateWindowCount;
    state.sensorRateHz = events * 1000 / elapsed;
    state.motionRateWindowAt = now;
    state.motionRateWindowCount = state.motionEventCount;
  }
  setText(elements.signal, state.sensorRateHz > 0
    ? `${state.sensorRateHz.toFixed(0)} Hz 采集中`
    : "传感器在线");
}

function setText(element, value) {
  if (element.textContent !== value) element.textContent = value;
}

function renderSnapshot(snapshot) {
  if (document.body.dataset.runState !== snapshot.state) {
    document.body.dataset.runState = snapshot.state;
  }
  if (snapshot.state === "calibrating") {
    elements.calibrationProgress.value = snapshot.calibrationProgress;
  }
  const content = stateContent(snapshot.state);
  setText(elements.stateCode, content.code);
  setText(elements.title, content.title);
  setText(elements.description, content.description);
  const percentage = Math.round((snapshot.confidence || 0) * 100);
  setText(elements.confidence, `${percentage}%`);
  if (elements.confidenceBar.value !== percentage) elements.confidenceBar.value = percentage;
  setText(elements.cadence, (snapshot.cadenceHz || 0).toFixed(2));
  setText(elements.still, snapshot.stillForMs > 0
    ? `${Math.round(snapshot.stillForMs)} ms`
    : "--");
  setText(elements.steps, String(snapshot.stepCount || 0));
}

const labels = {
  idle: {
    code: "IDLE / 等待校准",
    title: "准备开始",
    description: "用正式跑步时持机的手横握手机，屏幕面向自己，手肘自然弯曲。点击后保持同一握法不动约 1.2 秒。",
  },
  calibrating: {
    code: "CALIBRATING / 校准中",
    title: "请保持静止",
    description: "正在学习方向与重力基线。保持同一握姿和位置约 1.2 秒，不要平放手机或换手。",
  },
  ready: {
    code: "READY / 校准完成",
    title: "看电脑信号灯",
    description: "绿灯开始摆臂。保持刚才的握法，用整条手臂自然前后摆动，不要只转动手腕。",
  },
  running: {
    code: "RUNNING / 跑步中",
    title: "正在摆臂",
    description: "已检测到持续摆臂。绿灯保持稳定节奏，黄灯准备停，红灯亮起时必须收住动作。",
  },
  stopped: {
    code: "STOPPED / 已停止",
    title: "动作已停止",
    description: "未检测到持续摆臂，角色应停止前进。等到绿灯，再次稳定摆臂即可恢复。",
  },
};

// The detector reports motion, not the computer's current traffic light.
function stateContent(runState) {
  if (runState === "calibrating") return labels.calibrating;
  if (state.linkLost) {
    return {
      code: "连接中断",
      title: "正在重连",
      description: "请确认手机与电脑仍在同一 Wi-Fi，保持页面打开，等待自动重新连接。",
    };
  }
  if (state.roomFull) {
    return { code: "四条赛道均已分配", title: "房间已满", description: "请等待空余赛道，再加入比赛。" };
  }
  if (state.matchEnded) {
    return {
      title: state.finalRank ? `第 ${state.finalRank} 名` : "比赛结束",
      code: "FINISH / 比赛结束",
      description: "请在电脑上查看比赛结果。再来一局时，保持同一只手和刚才的握法。",
    };
  }
  if (state.sensorMissing) {
    return {
      code: "SENSOR / 传感器无数据",
      title: "检查体感权限",
      description: "当前未收到手机动作数据。请检查浏览器的体感权限，等待数据恢复。",
    };
  }
  if (state.phoneReady && !state.matchRunning) {
    return {
      code: labels[runState]?.code || labels.ready.code,
      title: "等待开赛",
      description: "校准完成，已就绪。等电脑开始后，用整条手臂自然前后摆动，不要只转动手腕。",
    };
  }
  return labels[runState] || labels.idle;
}

document.addEventListener("visibilitychange", async () => {
  if (document.visibilityState === "visible" && state.sensorsReady) {
    await requestWakeLock();
  }
});

function closeDemo() {
  if (!elements.demo.hasAttribute("open")) return;
  if (elements.demo.close) elements.demo.close();
  else elements.demo.removeAttribute("open");
  elements.demoButton.focus({ preventScroll: true });
}

elements.demoButton.addEventListener("click", () => {
  if (elements.demo.showModal) elements.demo.showModal();
  else elements.demo.setAttribute("open", "");
});
elements.closeDemo.addEventListener("click", closeDemo);
elements.calibrate.addEventListener("click", beginDetection);
elements.fullscreen.addEventListener("click", enterFullscreen);
setInterval(reportDetection, 50);
connectSocket();
