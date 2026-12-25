# 验证记录 — P4Bluetooth 3.17.3 Wi-Fi Hybrid + Firmware Dashboard

日期：2026-12-25。环境：macOS arm64、Xcode 27.3、Python 3.11、Playwright 1.54（Chrome headless）、`lief`、iOS 27.3 Simulator（Safari iframe 视口抽测）。

## v3.17.3：固件网页专属功能

| 检查 | 结果 |
|---|---|
| 最新固件输入 | `P4can-No-Reboot-v3.29.3-v99-rev3-32m-full.bin`（32 MiB），SHA-256 `864f9e72…cc55134f`，与 release asset digest 一致 |
| 固件内 HTML | 在 app 区找到唯一 gzip 流并解压出 `INDEX_HTML_GZ`：880,284 字节，SHA-256 `aa237730e7d02d88a4038c82d02c224298c07312c3e00396e5ad2872856d0d0d`；六页：首页 / 控制 / 蓝牙设备 / 实验 / 非凡 / 设置 |
| 网页专属功能识别 | 从 v99 dashboard 提取 144 个 `/api/...` 路由，与原版 3.17.1 HTML 的 48 个路由比较：仅 web 的 109 个（如 `/api/climateheat/*`、`/api/sy910/*`、`/api/lab/*`、`/api/capture/*`、`/api/fflab` 等）；v99 后台的六页 DOM/功能完整 |
| In-app 集成 | 维护 tab 顶部新增 `固件网页功能` 卡片；按钮打开 `#p4fwOverlay`，iframe 加载 `http://<p4wifiState.host>/`；原 CSP 追加 `frame-src http: https:`；顶部有完成/刷新 |
| iframe smoke（Chromium） | 真实 v99 解包 HTML 通过 `page.route` 服务在 host 127.0.0.1:8080；点击卡片后 iframe 加载，`#bottomNav .navbtn` 数量 6（首页 / 控制 / 蓝牙设备 / 实验 / 非凡 / 设置），完成按钮关闭 overlay；top 页 5 tab 不变、page error 0 |
| iframe 视口（iOS Safari 模拟器） | 在模拟器 Safari 打开本地 iframe 测试页：外层 `innerWidth=402`，同源 iframe `innerWidth=402` —— iOS WebKit 没有 Chromium headless 在 DPR>1 下的 iframe meta-viewport 缩小问题 |
| 仪表数据 WiFi 优先（smoke 断言） | 同时 online：`bridgeGet('/api/nag/stats')`、`bridgeGet('/api/snapshot?groups=home-fast')`、`bridgeGet('/api/preheat/stats')` 全部经 WiFi (`via:wifi`)；BLE 计数不变。orig 仪表 UI/函数未改 |
| 打包 | `P4CAN-v3.17.3-wifi-hybrid-unsigned.ipa`：SHA-256 `9f777d1392b89211137a58d1763fd98829e0ecf42ab9846d49b27f671ded05a9`；Info.plist 3.17.3 / 45；`unzip -tq` 通过；含修改后 index.html（SHA-256 `292c09234e05287e1bc92bcde0115e9aaddad4a13929f4bfca88b12b18a1d773`）与 P4WiFiBridge.framework 1.1 |

## v3.17.2 基础验证：仍有效

| 检查 | 结果 |
|---|---|
| 原始基线 | `index.html` SHA-256 `9aa5c347…e55a0b6`，版本 3.17.1；原二进制 SHA-256 `2a351d74…d41bcc0d` |
| `scripts/build_framework.sh` | iOS arm64 framework 编译成功；Foundation/WebKit；deployment 15.0 |
| Binary patching | LIEF 加库成功；`otool -L` / `dyld_info -dependents` 可见 `@executable_path/Frameworks/P4WiFiBridge.framework/P4WiFiBridge`；符号数 1914 保持 |
| `tests/run_objc_tests.sh` | `P4WiFiTransportSmoke: all assertions passed`；`P4WiFiInjectorSmoke: all assertions passed` |
| `tests/page_smoke.py` | `PAGE_SMOKE_OK`：5 个原版 tab；WiFi 行/编辑区；WiFi-first bridgeFetch；`via:"ble"` 回落；HTTP error 不回落；编辑保存地址；page error 0 |
| HTML 语法 | Node `new Function` 通过；原版 5 个 `data-tab` 与 nav 数仍为 5；8 个 `p4wifi*` id 唯一 |

## 未执行 / 边界

- **没有真 iPhone、实际 WKWebView 或真实 BLE+WiFi 外设**。原版 binary 是 iphoneos arm64，不能在本机 iOS Simulator 跑；无法验证真机 dlopen、签名、WKScriptMessageHandlerWithReply 回调、Cookie/401 与真实 Bluetooth/WiFi 实效。
- v99 后台 iframe 的 smoke 是 Chromium 渲染；在 iOS Safari 模拟器单独确认了 iframe innerWidth，但没有在 App 的 WKWebView 中实拍。截图不是实际 WKWebView。
- 原版页面车控仍以 BLE `state.connected/apiReady` 为解锁前提（WiFi 是 BLE 连接之上的优先数据通道）；新增的固件后台 iframe 只依赖 WiFi，可在 BLE 未连接时单独打开。
- `/api/state`、`/api/cmd`、扫描/连接/断开仍走 BLE（原版语义）；传输层超时后的 BLE 回退可能让同一 POST 被重试一次。
- 原版无源码，补丁依赖动态库注入 + 方法 swizzle；升级原版后不保证直接适用。未验证签名工具是否自动重签内嵌 framework。
