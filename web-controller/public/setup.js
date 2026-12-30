const elements = {
  download: document.querySelector("#download-ca"),
  openPhone: document.querySelector("#open-phone"),
  confirmTrust: document.querySelector("#confirm-trust"),
  address: document.querySelector("#phone-address"),
  fingerprint: document.querySelector("#ca-fingerprint"),
  iosTab: document.querySelector("#ios-tab"),
  androidTab: document.querySelector("#android-tab"),
  interfaceName: document.querySelector("#interface-name"),
  stepDownload: document.querySelector("#step-download"),
  stepTrust: document.querySelector("#step-trust"),
  stepConnect: document.querySelector("#step-connect"),
  downloadStatus: document.querySelector("#download-status"),
  trustStatus: document.querySelector("#trust-status"),
  connectStatus: document.querySelector("#connect-status"),
  processResult: document.querySelector("#process-result"),
  resultTitle: document.querySelector("#process-result-title"),
  resultDetail: document.querySelector("#process-result-detail"),
  iosCard: document.querySelector("#ios-card"),
  androidCard: document.querySelector("#android-card"),
  iosBadge: document.querySelector("#ios-card-badge"),
  androidBadge: document.querySelector("#android-card-badge"),
  platformResult: document.querySelector("#platform-result"),
  toast: document.querySelector("#toast"),
};

const STORAGE_KEY = "red-light-runner-setup-progress-v2";
const isIOS = /iPad|iPhone|iPod/.test(navigator.userAgent)
  || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
const isAndroid = /Android/i.test(navigator.userAgent);
const progress = loadProgress();
let selectedSystem = isAndroid ? "android" : "ios";
let toastTimer = null;

function loadProgress() {
  try {
    const stored = JSON.parse(localStorage.getItem(STORAGE_KEY) || "{}");
    return {
      downloaded: stored.downloaded === true,
      trusted: stored.trusted === true,
      opened: stored.opened === true,
    };
  } catch {
    return { downloaded: false, trusted: false, opened: false };
  }
}

function saveProgress() {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(progress));
  } catch {
    // Progress still works for the current page when storage is unavailable.
  }
}

function showToast(message) {
  clearTimeout(toastTimer);
  elements.toast.textContent = message;
  elements.toast.hidden = false;
  toastTimer = setTimeout(() => {
    elements.toast.hidden = true;
  }, 3200);
}

function setStep(element, stateName, statusElement, text) {
  element.dataset.state = stateName;
  statusElement.textContent = text;
}

function renderPlatformGuide() {
  const ios = selectedSystem === "ios";
  elements.iosTab.setAttribute("aria-pressed", String(ios));
  elements.androidTab.setAttribute("aria-pressed", String(!ios));
  elements.iosCard.hidden = !ios;
  elements.androidCard.hidden = ios;
  elements.iosBadge.textContent = isIOS ? "当前设备 · Safari" : "Safari";
  elements.androidBadge.textContent = isAndroid ? "当前设备 · Chrome / Edge" : "Chrome / Edge";
  if (ios && isIOS) {
    elements.platformResult.textContent =
      "已识别为 iPhone / iPad：请使用 Safari 下载并安装，再到“证书信任设置”开启完全信任。";
  } else if (!ios && isAndroid) {
    elements.platformResult.textContent =
      "已识别为 Android：请在系统安全设置中通过“安装 CA 证书”安装下载的文件。";
  } else if (!isAndroid && !isIOS) {
    elements.platformResult.textContent =
      "未识别手机系统：请根据实际设备选择 iPhone / iPad 或 Android 步骤操作。";
  } else {
    elements.platformResult.textContent = "正在查看其他系统的安装步骤，可随时切回当前设备。";
  }
}

function renderResult() {
  elements.confirmTrust.disabled = !progress.downloaded;
  elements.download.className = progress.downloaded ? "secondary-button" : "primary-button";
  elements.openPhone.className = progress.trusted ? "primary-button" : "secondary-button";
  if (!progress.downloaded) {
    setStep(elements.stepDownload, "active", elements.downloadStatus, "尚未下载");
    setStep(elements.stepTrust, "waiting", elements.trustStatus, "等待系统安装");
    setStep(elements.stepConnect, "waiting", elements.connectStatus, "等待打开");
    elements.processResult.dataset.state = "waiting";
    elements.resultTitle.textContent = isIOS ? "第 1 步请使用 Safari" : "请从第 1 步开始";
    elements.resultDetail.textContent =
      "首次连接先下载证书。已安装并信任这台电脑的证书，可直接打开检测页。";
    return;
  }

  setStep(elements.stepDownload, "done", elements.downloadStatus, "已开始下载");
  if (!progress.trusted) {
    setStep(elements.stepTrust, "active", elements.trustStatus, "等待安装并启用信任");
    setStep(elements.stepConnect, "waiting", elements.connectStatus, "等待信任完成");
    elements.processResult.dataset.state = "active";
    elements.resultTitle.textContent = "下载后，请继续安装并启用信任";
    elements.resultDetail.textContent =
      "按对应系统的步骤操作，完成后点击“我已完成安装并启用信任”。";
    return;
  }

  setStep(elements.stepTrust, "done", elements.trustStatus, "已确认安装并启用信任");
  setStep(
    elements.stepConnect,
    progress.opened ? "active" : "ready",
    elements.connectStatus,
    progress.opened ? "正在打开检测页" : "现在可以打开",
  );
  elements.processResult.dataset.state = progress.opened ? "opening" : "ready";
  elements.resultTitle.textContent = progress.opened ? "正在打开检测页…" : "证书准备完成";
  elements.resultDetail.textContent = progress.opened
    ? "若 HTTPS 页面成功打开并完成握手，手机端将突出显示“P1 连接成功”或对应的 P2–P4。"
    : "点击第 2 步“打开检测页”。连接成功后手机页面会明确显示 P1–P4 中分配到的赛道。";
}

async function loadInfo() {
  try {
    const response = await fetch("/api/info", { cache: "no-store" });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const info = await response.json();
    elements.download.href = info.caCertificateUrl || "/ca.cer";
    elements.openPhone.href = info.phoneUrl || "/go";
    elements.address.textContent = info.phoneUrl
      ? `当前检测页：${info.phoneUrl}`
      : "未检测到 WLAN，请先让电脑和手机连接同一个 Wi-Fi";
    elements.fingerprint.textContent = info.caCertificateFingerprint || "不可用";
    elements.interfaceName.textContent = info.preferredInterface || "WLAN";
  } catch (error) {
    elements.address.textContent = `无法读取局域网信息：${error.message}`;
    elements.processResult.dataset.state = "error";
    elements.resultTitle.textContent = "无法取得连接地址";
    elements.resultDetail.textContent = "请确认发布版 Web 服务已启动，并刷新本页面重试。";
  }
}

for (const tab of [elements.iosTab, elements.androidTab]) {
  tab.addEventListener("click", () => {
    selectedSystem = tab === elements.iosTab ? "ios" : "android";
    renderPlatformGuide();
  });
}

elements.download.addEventListener("click", () => {
  progress.downloaded = true;
  progress.trusted = false;
  progress.opened = false;
  saveProgress();
  renderResult();
  showToast("证书下载已开始，请继续完成系统安装和完全信任");
});

elements.confirmTrust.addEventListener("click", () => {
  if (!progress.downloaded) return;
  progress.trusted = true;
  progress.opened = false;
  saveProgress();
  renderResult();
  showToast("信任状态已确认，现在可以打开检测页");
  elements.openPhone.focus({ preventScroll: true });
  elements.openPhone.scrollIntoView({ block: "center" });
});

elements.openPhone.addEventListener("click", () => {
  progress.opened = true;
  saveProgress();
  renderResult();
  showToast("正在打开检测页；成功后手机会显示 P几 连接成功");
});

// The opening message applies only while navigating, including on a cached return.
window.addEventListener("pageshow", () => {
  if (progress.opened) {
    progress.opened = false;
    elements.toast.hidden = true;
    renderResult();
  }
});
renderPlatformGuide();
renderResult();
loadInfo();
