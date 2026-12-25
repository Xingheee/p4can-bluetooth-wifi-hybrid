# 归属与许可

- 原版 P4Bluetooth iOS App（v3.17.1，Bundle `local.p4can.bluetooth`）及其中 `index.html` 由 baicyber 创作并发布。原版版权归原作者所有。本次修改是用户要求的个人兼容改版，未获取或宣称原作者的官方认可。
- 原版工程资料：
  - https://github.com/baicyber/P4can-No-Reboot
  - https://github.com/baicyber/P4can-Bluetooth （协议说明，MIT License，Copyright (c) 2026 baicyber）
- 修改部分（Wi-Fi 桥接源码、构建脚本、页面增补）位于本目录 `src/`、`scripts/`、`web/`，是为本次请求所写。它不重写原版 BLE `P4Link`，只通过动态库和运行时 swizzle 增加 WiFi 传输。
- 本目录不包含原作者 IPA 原文件；需要时由用户从自己的原始 IPA 构建。发布出的 IPA 包含原版二进制与 HTML，仅供该用户个人重签使用；再次分发前请确认原作者许可。
- Apple、iPhone、iOS 为 Apple Inc. 商标；Tesla 为 Tesla, Inc. 商标。本项目与二者无关联。

## Firmware v3.29.3-v99 dashboard

The firmware-only web dashboard shown inside the “固件网页功能” iframe is served
live by the user's P4-CAN; it is not bundled in this patch. For verification we
temporarily extracted the gzip HTML from the user-provided
`P4can-No-Reboot-v3.29.3-v99-rev3-32m-full.bin` (880,284 bytes, SHA-256
`aa237730e7d02d88a4038c82d02c224298c07312c3e00396e5ad2872856d0d0d`). The dashboard
belongs to baicyber / P4can-No-Reboot and is not redistributed here.
