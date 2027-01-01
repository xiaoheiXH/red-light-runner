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
const slider = document.querySelector("#sensitivity");
const gainKey = "runner-sensitivity";
function applySensitivity() {
  detector.setSensitivity(Number(slider.value) / 100);
  document.querySelector("#gain").value = slider.value + "%";
  localStorage.setItem(gainKey, slider.value);
}
slider.value = localStorage.getItem(gainKey) || "100";
slider.addEventListener("input", applySensitivity);
document.querySelector("#gain-reset").addEventListener("click", () => {
  slider.value = "100";
  applySensitivity();
});
applySensitivity();

const items = {
  swap: ["不义游戏", "选一位对手，交换你们的赛道进度。", "确认交换"],
  horn: ["喇叭", "模仿换灯提示音，实际灯色不变。", "按响喇叭"],
  banana: ["香蕉", "加速 20%，持续 15 秒。吃完获得香蕉皮。", "吃掉香蕉"],
  peel: ["香蕉皮", "随机扔到一条赛道前方，可能是自己。摔倒 1.5 秒算动。", "扔出香蕉皮"],
  stop: ["时间停止", "全场暂停 5 秒，只有你能跑。道具和陷阱一同暂停。", "停止时间"],
  void: ["无量空处", "对手发呆 15 秒，你可闯红灯。陷阱照常，结束后你将失控。", "发动无量空处"],
  hammer: ["雷神之锤", "随机劈自己、一位对手、全员或所有对手，各 25%。被劈后 3 秒算动。", "举锤引雷"],
  banner: ["假赛横幅", "5 秒内可闯红灯，免疫道具和陷阱。全员要跑回起点才算赢。", "举起横幅"],
  dice: ["骰子", "随机换成另一件道具，获得的道具不会自动使用。", "掷骰子"],
  blackout: ["拉闸", "全场变暗 15 秒，只照亮选手附近。看屏幕右侧亮起的信号灯。", "拉闸"],
  warp: ["错误传送", "前进或后退各 50%，最远到 90%。两种情况都有一半机会换到对手赛道。", "随机传送"],
  book: ["知识的海洋", "选一位对手扔书。命中后对手眩晕 5 秒，不能行动，眩晕不算动。", "扔出书本"],
  paint: ["染料", "在右侧信号灯上喷涂鸦 15 秒，红灯和绿灯各露出一小块。", "喷涂信号灯"],
  speaker: ["音响", "扛起音响放歌 30 秒，暂停背景音乐和换灯提示音。扛着不算动。", "打开音响"],
};
const pocket = document.querySelector("#pocket");
// Row-major order of the shared 4 × 4 game atlas. The last row ends with two UI symbols.
const iconOrder = ["swap", "horn", "banana", "peel", "stop", "void", "hammer", "banner",
  "dice", "blackout", "warp", "book", "paint", "speaker", "box", "finish"];
const itemIcon = document.querySelector("#item-icon");
const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
let pickupAnimation;

function showItemIcon(message) {
  const item = Object.hasOwn(items, message.item) ? message.item : "box";
  const previous = held?.item;
  const pickedUp = item !== "box" && (previous !== item ||
    (message.serial !== held?.serial && message.uses >= held?.uses));
  if (!held || previous !== message.item) {
    const index = iconOrder.indexOf(item);
    itemIcon.style.backgroundPosition = `${(index % 4) * 100 / 3}% ${Math.floor(index / 4) * 100 / 3}%`;
    itemIcon.dataset.item = item;
    pickupAnimation?.cancel();
  }
  if (pickedUp && itemIcon.animate && !reducedMotion.matches) {
    pickupAnimation?.cancel();
    pickupAnimation = itemIcon.animate([
      { transform: "scale(.65) rotate(-14deg)", opacity: .5 },
      { transform: "scale(1.12) rotate(5deg)", opacity: 1, offset: .52 },
      { transform: "scale(1) rotate(0)" },
    ], { duration: 290, easing: "ease-out" });
  }
}

const targets = document.querySelector("#item-targets");
const use = document.querySelector("#item-use");
let held = null;
let target = 0;
let targetKey = "";
let pending = 0;
function clearPocket() {
  held = null;
  target = pending = 0;
  targetKey = "";
  targets.replaceChildren();
  pocket.hidden = true;
  document.body.classList.remove("in-race");
}

function updatePocket(message) {
  if (held?.serial !== message.serial) {
    target = pending = 0;
  }
  pocket.hidden = false;
  showItemIcon(message);
  held = message;
  document.body.classList.add("in-race");
  const data = Object.hasOwn(items, message.item) ? items[message.item] : null;
  const targeted = ["swap", "book"].includes(message.item);
  const options = targeted ? message.targets : [];
  const key = JSON.stringify(options);
  if (key !== targetKey) {
    targetKey = key;
    if (!options.some(t => t.lane === target)) target = 0;
    targets.replaceChildren(...options.map(t => {
      const b = document.createElement("button");
      b.type = "button";
      b.textContent = "P" + t.lane + " " + t.name;
      b.dataset.lane = t.lane;
      b.addEventListener("click", () => {
        target = t.lane;
        updatePocket(held);
      });
      return b;
    }));
  }
  for (const b of targets.children) b.setAttribute("aria-pressed", Number(b.dataset.lane) === target);
  setText(document.querySelector("#item-title"), data?.[0] || "等待拾取");
  setText(document.querySelector("#item-info"), data?.[1] || "经过金色问号箱自动拾取，新道具会替换旧道具。");
  const lane = message.track ? message.track + " 道 · " : "";
  setText(document.querySelector("#item-tag"), lane + (data ? "剩余 " + message.uses + " 次" : "随身道具"));
  setText(document.querySelector("#item-effect"), message.status);
  const special = ["void", "stop", "banner"].includes(message.item);
  const speaker = message.item === "speaker";
  const danger = Boolean(data) && !message.protected && !special && !speaker && message.red;
  pocket.classList.toggle("danger", danger);
  setText(document.querySelector("#item-warning"), message.protected || special
    ? "效果生效后，红灯时也能行动。"
    : speaker ? "红灯也能开音响，实际摆臂仍算动。"
    : danger ? "红灯！现在使用会在动作结束后出局。" : "红灯使用普通道具会出局，选目标不算使用。");
  const choose = targeted && !target;
  use.disabled = !message.enabled || !data || choose || (pending !== 0 && pending === message.serial);
  use.hidden = !data;
  setText(use, choose ? (options.length ? "请先选对手" : "暂无可选对手") : data?.[2] || "等待拾取");
}
use.addEventListener("click", () => {
  if (!held || use.disabled || state.socket?.readyState !== WebSocket.OPEN) return;
  pending = held.serial;
  use.disabled = true;
  state.socket.send(JSON.stringify({ type: "item-use", serial: pending, target }));
  const serial = pending;
  setTimeout(() => {
    if (held && pending === serial) {
      pending = 0;
      updatePocket(held);
    }
  }, 850);
});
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
      if (!message.matchStarted || message.matchFinished) clearPocket();
    } else if (message.type === "item-state") {
      updatePocket(message);
    } else if (message.type === "match-start") {
      clearPocket();
      closeDemo();
      dismissJoinNotice();
      state.matchRunning = true;
      state.matchEnded = false;
      state.finalRank = 0;
      renderPlayerChip();
    } else if (message.type === "match-end") {
      clearPocket();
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
    clearPocket();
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
  if (state.matchRunning && held?.status && runState !== "idle") {
    const status = held.status;
    if (status === "已出局") {
      return { code: "OUT / 已出局", title: "本局出局", description: "可以放下手机，等待本局结算。" };
    }
    if (status.startsWith("眩晕")) {
      return { code: "被书本击中", title: status, description: "眩晕期间不能行动，红灯不计动作。恢复后请留意信号灯。" };
    }
    if (/^(时间冻结|发呆|失神|已暂停|滑退|摔倒)/.test(status)) {
      const description = status.startsWith("失神") ? "角色会随机走停，红灯照常判罚。"
        : status.startsWith("滑退") ? "正在后退，滑退时红灯免判。下一次遇到水潭也会免疫。"
        : status.startsWith("摔倒") ? "香蕉皮摔倒期间算动，红灯超过容错时间会出局。"
        : "暂时不能行动。恢复时请留意电脑信号灯。";
      return { code: "比赛状态", title: status.split(" · ")[0], description };
    }
    if (status.startsWith("雷击")) {
      return { code: "雷电持续中", title: status, description: "即使停止摆臂，雷击仍算动作。红灯累计超过 0.5 秒会出局。" };
    }
    if (held.protected) {
      return { code: "自由行动", title: status, description: "红灯期间可以摆臂前进，倒计时结束后恢复正常判定。" };
    }
  }
  if (state.matchRunning && held?.trip && runState !== "idle") {
    return { ...labels[runState], description: held.returning
      ? "返程中，继续按信号灯摆臂，跑回起点获胜。"
      : "已进入折返赛。到对面完成一半，自动转身后跑回起点。" };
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
