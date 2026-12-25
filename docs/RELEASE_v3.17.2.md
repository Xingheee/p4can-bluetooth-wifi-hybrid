# P4-CAN Bluetooth 3.17.2 · Wi-Fi Hybrid (原作者 3.17.1 + 补丁)

- 基线：baicyber P4Bluetooth `3.17.1 (43)`
- 版本：**3.17.2 (44)**，bundle id `local.p4can.bluetooth`
- 文件：`P4CAN-v3.17.2-wifi-hybrid-unsigned.ipa`（约 319 KB，arm64，iOS 15.0+）
- SHA-256：`088b2a86773bdd85769cebeb6f60aa7db731a8d376fb70369d4210fec68ef467`
- 状态：未签名。AltStore / Sideloadly / zsign 按自己的 Apple ID 重签；主 App 与 `P4WiFiBridge.framework` 必须同一个 Team/证书。

## 新增

- 首页原版「链路」卡片内加入 `Wi-Fi · 优先` 行与可折叠地址编辑区（不增删 tab、不改菜单顺序）。
- BLE 原版连接仍照常使用；BLE 连接后在 WiFi 可用时，`bridgeFetch` 的全部普通 `/api/*` 数据与控制请求优先走原生 HTTP。传输层失败自动回退原版 BLE 隧道；HTTP 错误不误回退。
- WiFi 探测、host 持久化、原生 URLSession（Cookie）、CSV 响应、超时/错误提示。保留原版 `/api/state`、`/api/cmd`、扫描/连接/断开走 BLE。
- 新 framework 只在原二进制上加一条 LC_LOAD_DYLIB；原版 BLE P4Link 未改。

## 已知边界

- 没有真 iPhone / WKWebView / 真实 BLE+WiFi 固件验证。页面用 Chromium + 模拟原生桥做回归，原生传输用 macOS smoke test，只验证代码逻辑和结构。
- 必须先用 BLE 连接原版；本补丁没有纯 WiFi 解锁 UI。
- 未修改原版五个菜单各项布局和卡片顺序；原版页面视觉保留。

## Screenshots

- [patched-home.png](../docs/patched-home.png)
- [patched-wifi-settings.png](../docs/patched-wifi-settings.png)

> 截图是 Chromium 里的模拟页面（不是实际 WKWebView / 真机）。详见 [README.md](../README.md)。
