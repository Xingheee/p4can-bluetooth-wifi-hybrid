# P4-CAN Bluetooth 3.17.3 · Wi-Fi Hybrid + v99 Firmware Dashboard

- 基线：baicyber P4Bluetooth 3.17.1 (43)
- 版本：**3.17.3 (45)**，bundle id `local.p4can.bluetooth`（会替换同 id 原版）
- 文件：`P4CAN-v3.17.3-wifi-hybrid-unsigned.ipa`（约 320 KB，arm64，iOS 15.0+）
- SHA-256：`9f777d1392b89211137a58d1763fd98829e0ecf42ab9846d49b27f671ded05a9`
- 状态：未签名。AltStore / Sideloadly / zsign 重签；主 App 与 `P4WiFiBridge.framework` 必须同一个 Team/证书。

## 新增（相对 3.17.2）

- **固件网页功能入口**：原版「维护」页顶部新增「固件网页功能」卡片，App 内打开全屏 iframe 加载固件自己提供的 WiFi 后台（`http://<host>/`），直接拥有 v99 后台的全部页面与接口：
  - 21 款方向盘/后排座椅加热、遥控器 55 项动作、原车帧学习回放、盲区提醒氛围灯；
  - LAB 的 CAN/DriverMonitoring 抓包、R79、Mode H、自动变道、召唤心跳等；
  - 非凡功能、S3XY/遥控器设备管理、连续 AP、CAN GPIO、诊断、固件升级、配置备份等；
  - v99 后台的六页：首页 / 控制 / 蓝牙设备 / 实验 / 非凡 / 设置。
- 顶部新增「完成 / 刷新」栏；关闭回到原版页面。
- 原版 5 个菜单、原有卡片顺序和原版 BLE 功能保持不变；**仪表（cluster）UI、样式、布局与功能源码零改动**。
- **仪表数据 WiFi 优先**：cluster 的 `/api/nag/stats`（速度）、`/api/snapshot?groups=home-fast`（CAN/状态）、`/api/preheat/stats`（温度）经同一 `bridgeFetch`；WiFi 可达时优先 WiFi，BLE 计数不变。测试覆盖了这三条路径。
- 原 CSP 追加 `frame-src http: https:`，用于内嵌固件页面。
- 复用已从 v99 full.bin 解包验证的 web dashboard（不是旧版固件文件）。

## WiFi 通道（延续 3.17.2）

- 首页链路卡内 `Wi-Fi · 优先` 行 + 设置 host（默认 192.168.4.1，NSUserDefaults）。
- BLE 连接后，普通 `/api/*` 数据/控制请求 WiFi 可用时优先；传输层失败回退原版蓝牙隧道；HTTP 错误不回落。`/api/state`、`/api/cmd`、扫描/连接/断开仍走 BLE。
- 保留原版 P4Link；仅新增 LC_LOAD_DYLIB + P4WiFiBridge 框架与 swizzle。

## 验证与边界

详见 [VERIFICATION.md](VERIFICATION.md)。

- 已验证（模拟环境）：v99 dashboard 从 full.bin 解包、iframe 加载、六页导航、仪表三条数据请求 WiFi 路由、原有页签保持。
- **无真 iPhone / 真 WKWebView / 真 BLE+WiFi 固件验证**；截图是 Chromium + 模拟消息桥，固件后台截图使用真实 v99 页面 + 本地 host。iOS Safari 模拟器确认 iframe innerWidth 与外层一致。
- 原版页面 Wi-Fi 只是蓝牙连接上的加速层；新固件 iframe 自身只要 WiFi 即可（但蓝牙功能仍需蓝牙）。
- 原版无源码，依赖动态库注入 + swizzle；升级原版后不保证适用。
