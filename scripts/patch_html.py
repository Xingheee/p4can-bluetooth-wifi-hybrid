#!/usr/bin/env python3
"""Add the Wi-Fi acceleration controls to the original v3.17.1 page.

Only the link card gets one inset block and one collapsible editor; the five
tab menu, page order and every existing card keep their original place.
Run: python3 scripts/patch_html.py <original index.html> web/index.html
"""
from pathlib import Path
import sys
import hashlib

SRC = Path(sys.argv[1] if len(sys.argv) > 1 else "web/index.html")
DST = Path(sys.argv[2] if len(sys.argv) > 2 else SRC)

CSS = r'''
/* ── P4 WiFi bridge additions ─────────────────────────────────────────────
   One compact row inside the existing 链路 card and a collapsible editor.
   Same variables, radii and glass layers as the original page; the five-tab
   menu / card order is untouched. */
.link-card .p4wifi-link{display:flex;align-items:center;gap:10px;margin-top:12px;padding-top:12px;border-top:1px solid var(--line);min-width:0}
.link-card .p4wifi-copy{display:flex;flex-direction:column;gap:2px;flex:1;min-width:0}
.link-card .p4wifi-title{font-size:13px;font-weight:650;letter-spacing:.2px}
.link-card .p4wifi-detail{font-size:12px;line-height:1.35;color:var(--muted);overflow-wrap:anywhere}
.link-card .p4wifi-link .dot{flex:0 0 auto}
.link-card .p4wifi-link .dot.warn{background:var(--warn)}
.link-card .p4wifi-link button{min-height:36px;padding:4px 11px;font-size:12px;flex:0 0 auto}
.link-card .p4wifi-editor{margin-top:10px;padding-top:10px;border-top:1px solid var(--line)}
.link-card .p4wifi-editor[hidden]{display:none!important}
.link-card .p4wifi-label{display:block;font-size:12px;color:var(--muted);margin-bottom:5px}
.link-card .p4wifi-row{display:flex;gap:8px;align-items:stretch}
.link-card .p4wifi-row input{flex:1;min-width:0;min-height:44px;border-radius:12px;border:1px solid var(--line);background:var(--input);color:var(--fg);padding:0 11px;font-size:16px}
.link-card .p4wifi-row input:focus-visible{outline:2px solid var(--accent);outline-offset:1px}
.link-card .p4wifi-row button{min-height:44px;flex:0 0 auto;padding:0 14px}
.link-card .p4wifi-editor .hint{margin-top:7px}
@media(prefers-reduced-motion:reduce){.link-card .p4wifi-link,.link-card .p4wifi-editor{transition:none}}
</style>
</head>'''

HTML = '''    <div class="btns">
      <button class="primary" id="btnConnect">连接</button>
      <button id="btnScan">扫描</button>
      <button class="ghost" id="btnDisconnect">断开</button>
    </div>
    <div class="p4wifi-link" id="p4wifiLink">
      <span class="dot" id="p4wifiDot" aria-hidden="true"></span>
      <div class="p4wifi-copy">
        <span class="p4wifi-title">Wi-Fi · 优先</span>
        <span class="p4wifi-detail" id="p4wifiDetail" role="status" aria-live="polite">连接蓝牙后检测</span>
      </div>
      <button class="ghost" id="p4wifiToggle" type="button" aria-expanded="false" aria-controls="p4wifiEditor">设置</button>
    </div>
    <div class="p4wifi-editor" id="p4wifiEditor" hidden>
      <label class="p4wifi-label" for="p4wifiHost">P4-CAN 的 Wi-Fi 地址</label>
      <div class="p4wifi-row">
        <input id="p4wifiHost" type="url" inputmode="url" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="192.168.4.1" aria-describedby="p4wifiHint">
        <button class="primary" id="p4wifiApply" type="button">应用</button>
      </div>
      <div class="hint" id="p4wifiHint">先在手机 Wi-Fi 加入 P4-CAN 热点或同一局域网。Wi-Fi 与蓝牙可同时连接；两者都可用时车控数据优先走 Wi-Fi，失败自动切回蓝牙。</div>
    </div>
    <div class="devlist" id="devList"></div>'''

JS = '''// ── Wi-Fi 加速通道（由注入的 P4WiFiBridge 提供；原蓝牙链路不变）
let p4wifiState = {host:'192.168.4.1', reachable:false, checking:false, error:'', lastCheck:0, lastSuccess:0};
let p4wifiProbeBusy = false;
function p4wifiApply(next) {
  if (!next || typeof next !== 'object') return;
  p4wifiState = Object.assign({}, p4wifiState, next);
  p4wifiRender();
}
function p4wifiRender() {
  const detail = $('p4wifiDetail');
  if (!detail) return;
  const host = p4wifiState.host || '192.168.4.1';
  $('p4wifiDot').className = 'dot' + (p4wifiState.reachable ? ' on' : (p4wifiState.error ? ' warn' : ''));
  if (p4wifiState.checking) detail.textContent = host + ' · 正在检测…';
  else if (p4wifiState.reachable) detail.textContent = host + (state && state.connected ? ' · 可用，优先使用' : ' · 可用，连接蓝牙后启用');
  else if (!state || !state.connected) detail.textContent = host + ' · 连接蓝牙后检测';
  else detail.textContent = host + ' · ' + (p4wifiState.error || '未检测到');
  const editor = $('p4wifiEditor');
  if (editor && !editor.hidden && document.activeElement !== $('p4wifiHost')) $('p4wifiHost').value = host;
}
async function p4wifiProbe() {
  if (p4wifiProbeBusy) return;
  // Wi-Fi is an accelerator for the BLE link, not a replacement. This also
  // delays the iOS Local Network permission prompt until the user connects.
  if (!state || !state.connected) { p4wifiRender(); return; }
  p4wifiProbeBusy = true;
  p4wifiState.checking = true;
  p4wifiState.error = '';
  p4wifiRender();
  try {
    const result = await api('/wifi/probe');
    if (result && result.wifi) p4wifiApply(result.wifi);
  } catch (error) {
    p4wifiState.error = error.message || 'Wi-Fi 探测失败';
    p4wifiState.checking = false;
    p4wifiRender();
  } finally {
    p4wifiProbeBusy = false;
  }
}
async function p4wifiSetHost() {
  const host = ($('p4wifiHost').value || '').trim();
  const button = $('p4wifiApply');
  button.disabled = true;
  try {
    const result = await api('/wifi/set-host', {method: 'POST', body: JSON.stringify({host})});
    if (result && result.wifi) p4wifiApply(result.wifi);
    $('p4wifiHint').textContent = '已保存。正在检测 Wi-Fi…';
    await p4wifiProbe();
    $('p4wifiHint').textContent = '先在手机 Wi-Fi 加入 P4-CAN 热点或同一局域网。Wi-Fi 与蓝牙可同时连接；两者都可用时车控数据优先走 Wi-Fi，失败自动切回蓝牙。';
  } catch (error) {
    $('p4wifiHint').textContent = '设置失败：' + (error.message || '未知错误');
    toast('WiFi 设置失败：' + (error.message || '未知错误'), true);
  } finally {
    button.disabled = false;
  }
}
$('p4wifiToggle').onclick = () => {
  const editor = $('p4wifiEditor');
  editor.hidden = !editor.hidden;
  $('p4wifiToggle').textContent = editor.hidden ? '设置' : '收起';
  $('p4wifiToggle').setAttribute('aria-expanded', String(!editor.hidden));
  if (!editor.hidden) { p4wifiRender(); $('p4wifiHost').focus(); }
};
$('p4wifiApply').onclick = p4wifiSetHost;
$('p4wifiHost').addEventListener('keydown', (event) => {
  if (event.key === 'Enter') { event.preventDefault(); p4wifiSetHost(); }
});

function bridgeFetch(path, opts) {
  return ble(async () => {
    if (!state || !state.connected) throw new Error('先连接 P4');
    if (!state.apiReady) throw new Error('固件不支持控制通道，刷 v3.29.3-ble2 及以上');
    if (opts?.shouldSend && !opts.shouldSend()) return null;
    // 两者都可用时 WiFi 优先。只有“传输层失败”才回退到下面的原蓝牙隧道；
    // HTTP 错误是固件真实的回答，原样交给页面处理。
    if (p4wifiState.reachable) {
      const result = await api('/wifi/fetch', {method: 'POST', body: JSON.stringify({
        host: p4wifiState.host,
        path,
        method: opts?.method || 'GET',
        body: opts?.body || ''
      })});
      if (result && result.wifi) p4wifiApply(result.wifi);
      if (result && result.via === 'wifi') return result.data ?? {};
    }
    return api('/b' + path, opts);
  });
}'''

INIT = '''p4wifiRender();
p4wifiProbe();
setInterval(() => { if (!document.hidden) p4wifiProbe(); }, 3500);'''


def replace_one(text: str, old: str, new: str, label: str) -> str:
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected exactly 1 anchor, found {count}")
    return text.replace(old, new, 1)


def main() -> None:
    text = SRC.read_text()
    before = hashlib.sha256(text.encode()).hexdigest()
    text = replace_one(text, "</style>\n</head>", CSS, "style anchor")
    text = replace_one(
        text,
        '''    <div class="btns">
      <button class="primary" id="btnConnect">连接</button>
      <button id="btnScan">扫描</button>
      <button class="ghost" id="btnDisconnect">断开</button>
    </div>
    <div class="devlist" id="devList"></div>''',
        HTML,
        "link card",
    )
    start = text.index("function bridgeFetch(path, opts) {")
    end = text.index("\n}", start) + 2
    text = text[:start] + JS + text[end:]
    text = replace_one(
        text,
        "    state = data.state;\n",
        "    state = data.state;\n    p4wifiRender();\n    if (state.connected && !wasConnected) p4wifiProbe();\n",
        "state render hook",
    )
    anchor = "refresh();\nsetInterval(refresh, 1500);"
    text = replace_one(text, anchor, anchor + "\n\n" + INIT, "startup probe hook")
    DST.parent.mkdir(parents=True, exist_ok=True)
    DST.write_text(text)
    print(f"patched {SRC} ({before[:12]}) -> {DST}")
    print("sha256:", hashlib.sha256(text.encode()).hexdigest())
    print("additions: CSS", len(CSS), "bytes; JS", len(JS), "bytes")


if __name__ == "__main__":
    main()
