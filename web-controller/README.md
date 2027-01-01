# 手机动作检测 Web 服务

手机通过局域网连接游戏电脑，浏览器处理体感数据，Node.js 将动作摘要转发给 Godot。无需安装手机 App。

## 当前能力

- 手机首次通过 HTTP 证书引导页安装本地 CA。
- 手机通过可信 HTTPS 页面读取动作传感器。
- 手机本地执行“校准 → 持续摆臂 → 停止摆臂”检测。
- 手机只发送约 100ms 一次的动作摘要，不发送原始传感器数组。
- 电脑网页通过 WSS 实时显示跑步中、已停止、置信度、摆臂频率和停止判定。
- Godot 通过同一 WSS 通道接收状态摘要。
- Godot 作为四人大厅和比赛规则权威，通过服务中继 P1–P4 分配、校准就绪、开局和最终名次。
- 手机断线或超过 2.5 秒无数据时，电脑端与 Godot 进入当前分配的“倒地眩晕”状态并停止移动。
- 二维码和所有手机 URL 都根据当前活动 WLAN 地址动态生成。

- 手机可将摇晃灵敏度设为 60% 至 180%，默认 100%，同一浏览器保留上次选择。
- 比赛中手机按当前道具显示图标、使用次数、可选对手和操作提示。手机发送使用请求，电脑端核对持有者、道具序号和目标，按收到请求时的灯色判定。
- 导出版使用随包的 Node.js 和 node-forge 在当前用户的 Godot 数据目录生成独立证书。下面的手动命令用于源码调试。

## 端口

| 用途 | 默认端口 | 协议 |
| --- | ---: | --- |
| 电脑检测台、手机 HTTPS、WSS | `3444` | HTTPS / WSS |
| 首次证书引导 | `3081` | HTTP |

可通过环境变量 `PORT` 和 `HTTP_PORT` 修改端口。修改后需要同步调整防火墙脚本参数以及 Godot 的 WebSocket 地址。

## 启动

```powershell
cd web-controller
powershell -NoProfile -ExecutionPolicy Bypass -File .\start.ps1
```

也可以双击 `start.cmd`。启动脚本会：

1. 检查 Node.js。
2. 首次启动时执行 `npm ci`。
3. 创建固定本地 CA。
4. 检查服务器证书是否覆盖当前 WLAN IP；不覆盖时自动续签。
5. 启动 HTTPS 和证书引导服务。

启动时也会检查 `3444/3081` 入站规则。首次缺少规则时会弹出一次 Windows UAC，批准后仅向本地子网放行。

启动后打开：

```text
https://localhost:3444/dashboard.html
```

## 手机首次设置

1. 手机和电脑连接同一个 Wi-Fi。
2. 扫描电脑检测台上的二维码。
3. 打开的是 `http://<当前WLAN IP>:3081/setup.html`，不是检测页本身。
4. 下载 `red-light-runner-ca.cer`。
5. iPhone 在“设置 → 通用 → 关于本机 → 证书信任设置”中启用完全信任。
6. Android 在“安全/凭据”中安装为 CA 证书。
7. 回到设置页，点击“打开检测页”。

手机 CA 是固定的。局域网 IP 变化时只会重新签发服务器证书，通常无需再次在手机安装 CA。

首次连接时，请核对这台游戏电脑生成的 Red Light Runner Local CA。

> iOS 建议使用 Safari。传感器权限必须由用户点击按钮触发，不能在页面加载时自动申请。

## 校准握持规范

校准的目标是记录玩家正式跑步时手机的方向与重力基线，因此不要把校准姿势和实际游玩姿势分开：

1. 用正式跑步时携带手机的那只手握持，左手或右手都可以。
2. 手机横屏，屏幕面向自己，手机位于身体正前方，手肘自然弯曲，不要贴紧胸口。
3. 不要将手机平放在桌面、腿上或初始竖直/水平以外的临时位置进行校准。
4. 点击“校准并开始检测”后，保持同一握姿、同一位置约 `1.2s`，不要转腕或换手。
5. 看到“等待开赛”后保持同一握法。电脑开赛亮绿灯时，用整条手臂自然前后摆动，避免只转动手腕。
6. 如果中途换手、改变手机朝向或重新拿起手机，建议再次校准。

每位玩家都应使用自己的手机和固定握法独立校准；4P 模式下不同玩家之间的握持角度不要求一致。

## Windows 本机信任

电脑浏览器首次打开 `https://localhost:3444/dashboard.html` 时，如果提示证书不受信任，可执行：

```powershell
npm run trust
```

该脚本只把项目 CA 加入当前 Windows 用户受信任根证书，不修改系统级所有用户证书。

## 防火墙

如果手机无法连接，在管理员 PowerShell 中运行：

```powershell
cd web-controller
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup-firewall.ps1
```

新规则只允许 `LocalSubnet` 访问 TCP `3444` 和 `3081`，不向公网开放。旧项目的 `3443/3080` 规则不会复用到新工程。

## 检测状态

| 状态 | 含义 |
| --- | --- |
| `idle` | 尚未校准 |
| `calibrating` | 正在采集静止重力基线 |
| `ready` | 校准完成，等待持续摆臂 |
| `running` | 已识别持续周期性摆臂 |
| `stopped` | 连续静止或运动周期性消失 |

检测器使用去重力、滑动窗口、重采样、周期相关性、起跑保持和停止保持。起跑和停止使用独立判据：

- `ready → running` 继续使用原起跑条件：周期窗口、周期相关性、运动幅度和 `500ms` 起跑保持不变。
- `running → stopped` 使用更宽松的停止条件：静止窗口 `150ms`、原始帧变化 `<1.2`、角速度 `<50°/s`，并确认短时跑步节奏消失。
- 较稳定时快速停止约 `0.4–0.6s`；即使手部明显抖动，也会在约 `1.7s` 内通过宽松路径或节奏丢失兜底停止。
- 状态切换会立即发送，不必等待下一次 100ms 常规摘要。

当前合成测试输入可稳定进入 `running`，检测到的摆臂频率位于 `1.3–2.2 Hz` 校验范围；手抖停止测试覆盖轻微和明显抖动两种情况。

`RunningDetector.forceStop(now, "red_light")` 已预留为后续红灯急停接口。

## WebSocket 消息

连接地址：

```text
wss://<当前电脑地址>:3444/ws
```

客户端先发送角色声明：

```json
{
  "type": "hello",
  "role": "phone",
  "phoneId": "可选稳定ID",
  "name": "手机名称"
}
```

允许的角色为 `phone`、`dashboard`、`godot`。只有 `phone` 可以上报动作摘要：

```json
{
  "type": "run-telemetry",
  "state": "running",
  "running": true,
  "confidence": 0.91,
  "cadenceHz": 1.72,
  "stillForMs": 0,
  "stepCount": 7
}
```

服务端会重新构造白名单字段后转发给电脑页面和 Godot，原始传感器字段不会继续传递。

手机完成校准时发送准备状态：

```json
{
  "type": "player-ready",
  "ready": true
}
```

服务端添加稳定的 `phoneId` 后转发给 Godot。Godot 使用 `lobby-state` 广播最多四名玩家的赛道、颜色、连接和就绪状态；使用 `match-start`、`match-end` 广播开局和最终名次。第五台手机会收到 `lobby-full`，不会被分配到已有赛道。

手机连接关闭时，服务端向 `dashboard` 和 `godot` 广播 `controller-offline`，其中 `running` 固定为 `false`。

## 测试

```powershell
npm test
npm run check
npm run smoke
```

- `npm test`：合成校准、持续摆臂、停止摆臂、周期相关性和红灯急停。
- `npm run check`：检查 Node 和浏览器脚本语法。
- `npm run smoke`：临时启动服务，验证 HTTPS、HTTP 证书引导、动态 URL、二维码、WSS 中继、字段过滤和断线停止。

## 文件说明

| 路径 | 作用 |
| --- | --- |
| `server.mjs` | HTTPS、HTTP 证书引导、二维码、WSS 中继 |
| `public/run-detector.js` | 手机端跑步检测器 |
| `public/phone.html` / `phone.js` | 横屏手机检测页面 |
| `public/dashboard.html` / `dashboard.js` | 电脑实时联调页面 |
| `public/setup.html` / `setup.js` | 手机证书安装说明 |
| `scripts/setup-cert.ps1` | 固定 CA 与动态 IP 服务器证书 |
| `scripts/setup-firewall.ps1` | 新工程专用防火墙规则 |
| `certs/` 和 `../certificates/` | 运行时生成，不提交私钥和证书 |

## 常见问题

### 手机页面显示“不是私密连接”

CA 未安装、未启用完全信任，或服务器证书续签后浏览器缓存了旧连接。先完成设置页步骤，然后完全关闭手机浏览器再打开。

### 手机扫码后打不开设置页

确认手机与电脑处于同一 Wi-Fi、电脑网络未被设置为访客隔离、`3081` 防火墙规则允许“本地子网”访问。检测台会显示当前选择的 WLAN 接口。

### 校准完成后摆臂无反应

确认页面地址栏是带锁的 HTTPS，并在点击“校准并开始检测”时允许“运动与方向访问”。iOS 需要使用 Safari。

### 电脑页面显示“信号中断”

手机网页被切到后台、Wi-Fi 切换或浏览器回收了页面。系统已切换为停止保护，返回手机检测页并继续摆臂即可恢复。
