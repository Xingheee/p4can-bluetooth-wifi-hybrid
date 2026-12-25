# 验证记录 — P4Bluetooth 3.17.2 Wi-Fi Hybrid

日期：2026-12-25。环境：macOS arm64、Xcode 27.3、Python 3.11、Playwright 1.54（Chrome headless）、`lief`。

## 已执行

| 检查 | 结果 |
|---|---|
| 原始基线 | 原 `index.html` SHA-256 `9aa5…a0b6`；版本 3.17.1；原二进制 SHA-256 `2a351d…bcc0d` |
| `scripts/build_framework.sh` | iOS arm64 framework 编译成功；Foundation/WebKit；deployment 15.0 |
| `scripts/build_patched_ipa.sh` | IPA 生成成功，`unzip -tq` 通过；Info.plist 3.17.2 / 44；`otool -L` + `dyld_info -dependents` 显示新增 `@executable_path/Frameworks/P4WiFiBridge.framework/P4WiFiBridge`；原二进制符号数 1914 保持 |
| `tests/run_objc_tests.sh` | `P4WiFiTransportSmoke: all assertions passed`；`P4WiFiInjectorSmoke: all assertions passed`（假 `_TtC11P4Bluetooth15PanelController` 上 swizzle、`/wifi/status` 处理、原路径回落） |
| `python3 tests/page_smoke.py` | `PAGE_SMOKE_OK`：5 个 tab 原样；WiFi 行和编辑区；WiFi-first `bridgeFetch`；`via:"ble"` 回落；HTTP error 不回落 |
| HTML | Node 语法检查通过；唯一 5 个 `data-tab`、5 个 nav；8 个 `p4wifi*` id 唯一；`diff --strip-trailing-cr` 只有新增行 |
| SHA-256 | `088b2a86773bdd85769cebeb6f60aa7db731a8d376fb70369d4210fec68ef467` |

## 未执行

- 没有真 iPhone、iOS 设备、WKWebView 真机或真实 P4-CAN BLE/WiFi 外设。原版 binary 为 iphoneos arm64，不能在 iOS Simulator 运行，因此无法验证真机 dlopen、签名、WKScriptMessageHandlerWithReply 回调、Cookie/401、WiFi 路由、真实蓝牙链路。
- 页面/状态/传输均为模拟环境验证；截图来自 Chromium，并非 WKWebView。
- 未验证安装后的 framework 是否被所有签名工具自动重签；可能需要手动同 Team 重签 framework。
