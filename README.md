# P4-CAN Bluetooth App · Wi-Fi Hybrid（基于原作者 3.17.1）

这份产物**不是另写的车控 App**：它直接以原作者 baicyber 的 P4Bluetooth `3.17.1` IPA 为底，保留原有的五项菜单、原始 HTML 页面、原始 BLE `P4Link` 和全部原生桥接逻辑。仅增加了「Wi-Fi 加速通道」。

- 原始版本：`3.17.1 (43)`，`local.p4can.bluetooth`
- 修改后版本：**`3.17.2 (44)`**（同一 bundle id；安装会替换原版）
- IPA：[dist/P4CAN-v3.17.2-wifi-hybrid-unsigned.ipa](dist/P4CAN-v3.17.2-wifi-hybrid-unsigned.ipa)（319 KB，未签名 arm64，iOS 15+）
- SHA-256：`088b2a86773bdd85769cebeb6f60aa7db731a8d376fb70369d4210fec68ef467`

## 两项界面截图

| 原版首页 + Wi-Fi 状态行 | Wi-Fi 地址设置（在原版链路卡片内展开） |
|---|---|
| ![patched home](docs/patched-home.png) | ![wifi settings](docs/patched-wifi-settings.png) |

> 截图是 `web/index.html` 在 Chromium 中、用模拟的原生消息桥呈现的结果（iOS 模拟器不能运行原作者 arm64 真机二进制）。实际 App 会在原版 `WKWebView` 里加载同一页面，原版样式变量、五标签 Dock 与卡片顺序都保留。没有真机 BLE 或 iOS WKWebView 验证。

## 改了什么

### 1. 原版功能/菜单不动

- **五个菜单、菜单顺序、卡片顺序、原版 BLE 连接与扫描逻辑都没有改。** 仅在首页已有的「链路」card 里追加一行 Wi-Fi 状态和可折叠的地址编辑区。
- 原版 `P4Bluetooth` 原生二进制代码本体未重新实现。唯一改动是一条 `LC_LOAD_DYLIB`（指向新增的 `P4WiFiBridge.framework`）＋ Info.plist。
- 原版 `index.html` 只做了几处**追加**：WiFi 行/编辑区、`p4wifi*` CSS/JS、`bridgeFetch` 的 WiFi 优先分支、BLE 连接后的一次状态钩子。五项菜单与页面结构没有移动。
- 原版 `index.html` SHA-256（基线）：`9aa5c347e0e3fb746c9fa1678d866acbbd2438477b3b33f9278308e64e55a0b6`
- 修改后 `web/index.html` SHA-256：`670911cdcf68feb5c38b930667006f27732c5eba15178a15c67e1797d4fbe970`
- 原版二进制 SHA-256（基线）：`2a351d74ccddbba54568c5cc5eeeba87d0c7fe91f63e2e2d7ad7aa73d41bcc0d`

### 2. 加入同时连接、Wi-Fi 优先的 WiFi 通道

- 原版通过蓝牙连接 P4-CAN 后，页面即可在同一张「链路」卡里看到 `Wi-Fi · 优先`：
  - 默认地址 `192.168.4.1`；点「设置」可改成 `host` / `host:port` / `http://host[:port]`，保存在 `NSUserDefaults`（`p4wifi.host`）。
  - 已加入 P4-CAN 热点或同一局域网时，面板自动探测并显示「可用，优先使用」。Wi-Fi 不可用时通过原版蓝牙继续工作，并显示原因。
  - App 不主动断开蓝牙：**BLE 连接始终保留，WiFi 只是加速层**；两个链路可以同时在线。
- **优先级**：当页面状态是 BLE 已连接且 `apiReady` 时，`bridgeFetch` 的普通 `/api/*` 请求如果 WiFi 可用就走原生 `URLSession` HTTP；HTTP 成功响应直接返回给原版页面。传输层失败才回退到原版 `api('/b/api/…')` 蓝牙隧道。HTTP 错误（如 401/404/500）是固件的真实回答，不触发回退。
- **仍走 BLE 的**：`/api/state` 状态轮询、`/api/cmd`（原版快捷开关的 `set` 行）、扫描/连接/断开，以及 OTA 等原版链路操作。固件 HTTP API 没有 `/api/cmd` 对应端，因此这些仍必须用 BLE。
- 保留原版 `P4Link` 的 BLE 初始化、扫描、连接、命令队列、重试、OTA 和网页桥的其余所有路由：这是原版功能能工作的关键。
- 为避免启动时就弹本地网络权限，WiFi 探测**只在 BLE 已连接后**开始；首次需要允许 iOS 本地网络权限。
- 新增的 `NSAppTransportSecurity` 允许访问用户设备的 HTTP 局域网地址；`NSLocalNetworkUsageDescription` 说明用途。

### 3. UI

只在原版风格内做扩展，不改菜单和布局：

- 沿用原版 CSS 变量、玻璃层、圆角、字号和 `.dot` 状态点；新行补了 44pt 输入/按钮、16px 输入字号（避免 iOS 自动放大）、`aria-expanded`/`aria-controls`/`aria-live`。
- 折叠式编辑区默认收起；点「设置」展开地址输入，再点「收起」。
- 新增行的文案写明：WiFi 与蓝牙同时连接；两者都有时优先 WiFi，失败自动切回蓝牙。
- 所有原有 tab 切换、控制页、设备页、按键页、维护页均未改变 DOM 结构。

## 技术实现（为什么功能仍然用原版）

原版 BLE 逻辑是原作者的 `P4Link`：服务发现、加密配对重试、命令队列、`who/st`、`set`、HTTP-over-BLE `api/apib/j/end` 与 OTA 全部原样保留。新增的 `P4WiFiBridge.framework` 只做两件事：

1. **`P4WiFiTransport`**：状态机 + `NSURLSession`。
   - 探测 `GET http://<host>/api/profile/status?probe=…`（3 秒超时；任何 HTTP 响应都说明 Wi-Fi 可达，即使返回 401）。
   - `fetchPath` 执行 `GET/POST /api/*`，默认 `application/json`，共享 `NSHTTPCookieStorage`（原版页面的连接密码令牌 → 固件 Set-Cookie 可在 WiFi 上正常工作）。
   - 返回 `{ok:true, via:'wifi', data:…}`；传输层失败返回 `{ok:true, via:'ble'}` 让原版 BLE 兜底；HTTP 非 2xx 返回 `{ok:false,error}`。
   - 支持原版 `/api/system/boot-capture.csv` 所需的 `{csv:text}` 响应。
   - `NSAllowsCellularAccess = NO`，避免设备不可达时误走蜂窝；`NSAppTransportSecurity` 允许 HTTP 局域网。
2. **`P4WiFiInjector`** + 运行时 swizzle：
   - 原版 `PanelController.userContentController:didReceiveScriptMessage:replyHandler:` 的 IMP 被替换成薄前端：只拦截 `/wifi/status`、`/wifi/probe`、`/wifi/set-host`、`/wifi/fetch`；其他所有消息原样调用原实现。
   - 未修改原版 Swift 方法结构，不重建 UI，不触碰 `P4Link.route`。

页面改动在 `scripts/patch_html.py`；从原始 HTML 可重复生成 `web/index.html`。

## 构建

依赖：Xcode command line tools、Python 3、`lief`（`pip install lief`）、原始 IPA。

```bash
cd p4can-bluetooth-wifi
python3 scripts/patch_html.py src/index.original.html web/index.html
scripts/build_framework.sh
scripts/build_patched_ipa.sh "/Users/wangyuchen/Downloads/P4-CAN-v3.17.1 (1).ipa"
# → dist/P4CAN-v3.17.2-wifi-hybrid-unsigned.ipa + .sha256
```

`build_patched_ipa.sh` 会验证原始 `index.html` 哈希与版本；`scripts/build_framework.sh` 用 `iphoneos` SDK、arm64、iOS 15.0 编译框架；然后用 LIEF 在主二进制加一条 `LC_LOAD_DYLIB`，并把 `P4WiFiBridge.framework` 放到 `Payload/P4Bluetooth.app/Frameworks/`。

### 安装

IPA 是**未签名**包。用 AltStore / Sideloadly / zsign 按自己的 Apple ID 重签；请确认 **主 App 与内嵌 `P4WiFiBridge.framework` 用同一个 Team/证书重新签名**。如果签名器没有自动处理嵌套 framework，先对 framework 签名再对 App 签名。Bundle id 保持 `local.p4can.bluetooth`，会替换同 id 的原版 App。
签名后首次连接蓝牙，再在 WiFi 里加入 P4-CAN 热点（或同一局域网），首页链路卡片里应出现 WiFi 状态；点「设置」可改 host。

## 验证

| 检查 | 结果 |
|---|---|
| 原版基线校验 | `index.html`、Info.plist、版本 3.17.1 与已知哈希/版本一致后开始 build |
| Binary patching | LIEF 加库成功；`otool -L` / `dyld_info -dependents` 可见 `@executable_path/Frameworks/P4WiFiBridge.framework/P4WiFiBridge`；符号数保持 1914；LIEF 能重新解析 Mach-O（chained fixups 保留） |
| Framework 编译 | clang iphoneos arm64 **成功**；链接 Foundation/WebKit；最小 iOS 15.0 |
| 原生传输测试 `tests/main.m` | **P4WiFiTransportSmoke: all assertions passed**：正常 host → probe 可达 → `/api/profile/status` GET 返回 JSON；错误 host → probe offline → fetch 返回 `via:"ble"`；非法 host/路径/method 拒绝 |
| swizzle 测试 `tests/injector_test.m` | **P4WiFiInjectorSmoke: all assertions passed**：假 `_TtC11P4Bluetooth15PanelController` 的方法被 swizzle，`/wifi/status` 被接收，非 WiFi 路径仍落到原实现 |
| 页面 smoke `tests/page_smoke.py`（Chromium headless + 模拟原生桥） | **PAGE_SMOKE_OK**：原版 5 tab 正常切换；WiFi 状态行渲染「可用，优先使用」；`bridgeFetch` 走 WiFi 而不走 BLE；`via:"ble"` 时回落到原 BLE 路由一次；HTTP error 不回落；编辑器/保存地址工作；page error 0 条 |
| HTML 语法 | Node `new Function` 解析 original 与 patched 脚本均通过；五个 `data-tab` 与 nav 数为 5；8 个 `p4wifi*` id 唯一 |
| Packaging | `unzip -tq` 通过；IPA 319 KB；Info.plist 3.17.2/44；含框架与修改后 index.html；SHA-256 见上 |

### **没有验证**（必须知道）

- **没有真 iPhone、iOS WKWebView 或真实 BLE 外设**。原作者的 binary 是 arm64 iphoneos，不能在本机 iOS Simulator 跑；无法验证真机 dlopen、代码签名、`WKScriptMessageHandlerWithReply` 回调线程、真实固件 HTTP API 的 Cookie/401 行为及蓝牙 BLE 实效。
- 上方截图是 Chromium 模拟页面 + 模拟原生桥，不是实际 WKWebView。
- **WiFi 通道是“BLE 连接之上的加速层”**：由于原版所有 UI 可用性以 `state.connected/apiReady`（来自 BLE）为准，本补丁**没有实现纯 WiFi、不连蓝牙就能解锁车控的 UI**。要保留原版所有功能，必须先像原版一样连接 BLE；连接后两者同时在线、普通 API 优先 WiFi。
- `/api/state`、`/api/cmd`、扫描/连接/断开仍走 BLE（这是原版语义）；网络请求超时后的 BLE 回退可能让同一 POST 被重试一次，真机使用中需注意。
- 原版二进制没有源代码，因此本补丁只能是二进制加动态库注入与方法 swizzle；升级原作者版本后补丁不保证直接可用。
- 原版 `v4.0.07` Android 版本与本 3.17.1 iOS 版本的实现细节可能不同；本补丁不依赖 Android 版本行为。

## 归属

- 原版 App 与页面：作者 **baicyber** 的 P4CAN-P4 Bluetooth `3.17.1` IPA。原版版权归原作者所有。
- 原版 App 链接：[baicyber/P4can-No-Reboot](https://github.com/baicyber/P4can-No-Reboot) / [P4can-Bluetooth](https://github.com/baicyber/P4can-Bluetooth)。
- 本补丁添加的 `P4WiFiBridge.framework` 源码与构建脚本在 `src/`、`scripts/`；不重写或替换原版页面控件。
- 本包不包含 Apple 证书/描述文件；未签名。

## 文件

- `web/index.html` — 修改后的原版页面（与 `src/index.original.html` 的差异仅为 WiFi 增补）。
- `src/P4WiFiTransport.{h,m}` — WiFi 原生 HTTP/探测/优先级实现。
- `src/P4WiFiInjector.m` — 对原版 `PanelController` 的消息 swizzle。
- `src/P4WiFiBridge-Info.plist` — framework Info。
- `scripts/patch_html.py`、`scripts/build_framework.sh`、`scripts/build_patched_ipa.sh`。
- `tests/main.m`、`tests/injector_test.m`、`tests/page_smoke.py`。
- `docs/patched-home.png`、`docs/patched-wifi-settings.png`。
- `dist/P4CAN-v3.17.2-wifi-hybrid-unsigned.ipa`、`.sha256`。
