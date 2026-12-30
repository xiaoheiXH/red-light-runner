# 一二三木头人 · 福州玩具运动会

**1–4 人同屏体感竞速游戏。** 每人一部手机，大家看同一块电脑屏幕。绿灯时原地摆臂，让自己的玩具机器人沿湖边赛道冲向牌楼。黄灯一亮，就得决定是再抢半步，还是提前收手。

![四位玩具选手在绿灯下沿湖面赛道竞速，右侧的木桶正在倒计时](docs/screenshots/race.png)

[快速启动](#快速启动) · [手机加入](#手机加入) · [比赛规则](#比赛规则) · [开发与测试](#开发与测试)

## 快速启动

电脑端使用 Windows、Godot 4.7.2 和 Node.js 20 或更高版本。请准备好 npm 和 OpenSSL，启动脚本可以使用 Git for Windows 自带的 OpenSSL。手机端通过浏览器读取运动传感器，无需安装 App。

1. 下载并解压仓库，或在 PowerShell 中执行下面的命令。

   ```powershell
   git clone https://github.com/xiaoheiXH/red-light-runner.git
   cd red-light-runner
   ```

2. 使用 Godot 标准版即可。将 `godot.exe` 加入 PATH 后双击 [一键启动.cmd](一键启动.cmd)，也可以在 PowerShell 中把下面的示例路径换成本机实际路径。

   ```powershell
   $env:GODOT_BIN = 'C:\Godot\godot.exe'
   .\一键启动.cmd
   ```

3. 首次启动需要联网下载 Node.js 依赖。脚本会在本机生成证书、启动手机服务并导入游戏资源。若 Windows 请求管理员权限，请核对本地子网的入站端口 `3081` 和 `3444`。关闭游戏后，启动脚本会停止本次启动的手机服务。

![游戏大厅可预览玩法，左侧显示四个席位，右侧为扫码加入区](docs/screenshots/lobby.png)

> 截图使用模拟玩家，大厅中的二维码已隐藏。实际运行时，大厅会根据电脑当前的局域网地址生成二维码。

## 手机加入

1. 电脑和手机连接同一个允许设备互访的 Wi-Fi。每位玩家用自己的手机扫描游戏大厅的二维码。
2. 首次连接时，按引导页提示安装这台电脑生成的本地 CA 证书，然后打开 HTTPS 检测页。只信任自己确认过的游戏电脑。具体步骤见[手机设置与常见问题](web-controller/README.md#手机首次设置)。
3. 选定一只手，横握手机，屏幕朝向自己，手肘自然弯曲。点击「校准并开始检测」，允许运动传感器访问，保持姿势约 **1.2 秒**。
4. 手机显示「等待开赛」后看向电脑。所有在线选手就绪，点击大厅开赛按钮或按空格。绿灯亮起后，用整条手臂自然前后摆动。中途换手请重新校准。

| 手机控制器 | 摆臂示范 |
| :---: | :---: |
| ![连接成功后校准手机并查看实时动作数据](docs/screenshots/controller.png) | ![横屏握持、手肘弯曲和自然摆臂的图解](docs/screenshots/arm-guide.png) |

## 比赛规则

| 信号 | 玩家动作 | 持续时间 |
| --- | --- | --- |
| 🟢 绿灯 | 原地摆臂前进 | 3–5 秒 |
| 🟡 黄灯 | 仍可前进，准备收住动作 | 1–2 秒 |
| 🔴 红灯 | 保持静止。本轮红灯期间累计动作超过 **0.5 秒**就会出局 | 通常 1–3 秒，有 10% 的概率持续 6–8 秒 |

在大厅设置中可以选择纯竞速或开启道具。开启后，除了看灯，还要看脚下和赛道两侧。

- **地刺**会让选手原地跺脚 1.1 秒。红灯时跺脚会计入动作时间，上限为 0.5 秒。单靠跺脚不会出局，期间继续主动摆臂仍可能犯规。
- **木桶**会在赛道左侧或右侧停留 3 秒，再横穿赛道。注意倒计时，提前调整步速。

比赛时按 `Esc` 或 `P` 暂停或继续。结算后按空格再来一局，按 `Esc` 返回大厅。

| 道具赛中的红灯判定 | 比赛结算 |
| :---: | :---: |
| ![选手分别遇到滚桶、地刺和红灯犯规](docs/screenshots/obstacles.png) | ![结算画面展示选手名次和成绩](docs/screenshots/results.png) |

## 开发与测试

手机浏览器在本机处理运动传感器数据，约每 100 毫秒发送一次动作摘要。Node.js 通过局域网 WebSocket 转发消息，Godot 负责分配赛道、判定灯色和结算名次。

| 目录或文件 | 内容 |
| --- | --- |
| [scripts/Main.gd](scripts/Main.gd) · [LightSchedule.gd](scripts/LightSchedule.gd) · [MatchRanking.gd](scripts/MatchRanking.gd) | 比赛流程、信号灯时序与名次 |
| [scripts/Runner.gd](scripts/Runner.gd) · [Course.gd](scripts/Course.gd) | 角色动作、碰撞反馈与场景 |
| [web-controller](web-controller/README.md) · [run-detector.js](web-controller/public/run-detector.js) | 手机控制器、动作检测与局域网服务 |
| [assets/models](assets/models) · [tools/blender](tools/blender) | Blender 源文件、导出模型和生成脚本 |
| [tests](tests) | 游戏规则、角色资源、音频与界面测试 |

在仓库根目录打开 PowerShell，设置好 `GODOT_BIN` 后，可独立运行以下检查。

```powershell
cd web-controller
npm.cmd ci
npm.cmd run cert
npm.cmd run check
npm.cmd test
npm.cmd run smoke
cd ..

& $env:GODOT_BIN --headless --path . --import
Get-ChildItem .\tests\test_*.gd | ForEach-Object {
    & $env:GODOT_BIN --headless --path . --script "res://tests/$($_.Name)" --quit-after 500
}
```

## 素材来源

- Kenney 的 [Mini Dungeon](assets/vendor/kenney/guild/License.txt) 和 [UI Pack](assets/vendor/kenney/ui/License.txt)，以及 Quaternius 的 [Robot](assets/vendor/quaternius/robot/License.txt) 使用 CC0 授权。
- 背景音乐《Lantern Sprint》和游戏音效的来源见[音频说明](assets/audio/LICENSES.txt)。公开版使用时长 180 毫秒的合成换灯提示音。
