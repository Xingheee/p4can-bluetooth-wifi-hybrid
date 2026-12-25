import json, os, sys, time
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
HTML = (ROOT / 'web' / 'index.html').as_uri()
V99 = Path(os.environ.get('P4FW_DASHBOARD_HTML', '/tmp/p4v99-dashboard-from-bin.html'))
CHROME = os.environ.get('CHROME_PATH', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')

INIT = r'''
(() => {
  window.__wifi = {host:'127.0.0.1:8080', reachable:false, checking:false, error:'', lastCheck:0, lastSuccess:0};
  window.__wifiFetchCount = 0;
  window.__bleCount = 0;
  window.__wifiSetHosts = [];
  window.__wifiFetchPaths = [];
  window.__wifiMode = 'wifi';
  const state = {
    connected:true, apiReady:true, busy:false, name:'P4-CAN', address:'蓝牙直连', mtu:247,
    status:{fw:'v3.29.3-v99-mock', up:'7200s', heap:'184320', can:'1', perm:'0', hs:'0', fog:'0', amb:'1', ambp:'5', ash:'0', ota:'0', ws:'0', wsp:'0'},
    error:'', ota:{active:false, available:false, sent:0, total:0, message:''}, connecting:false,
    log:['Wi-Fi bridge browser smoke']
  };
  window.webkit = {messageHandlers: {p4: {postMessage: async (msg) => {
    const path = msg.path || '';
    if (path === '/api/state') return {ok:true, state};
    if (path === '/wifi/status') return {ok:true, wifi: window.__wifi};
    if (path === '/wifi/probe') {
      window.__wifi = Object.assign({}, window.__wifi, {reachable:true, checking:false, error:'', lastCheck:Date.now(), lastSuccess:Date.now()});
      return {ok:true, wifi: window.__wifi};
    }
    if (path === '/wifi/set-host') {
      const req = JSON.parse(msg.body || '{}');
      window.__wifiSetHosts.push(req.host);
      window.__wifi = Object.assign({}, window.__wifi, {host:req.host, reachable:true, error:''});
      return {ok:true, wifi: window.__wifi};
    }
    if (path === '/wifi/fetch') {
      const req = JSON.parse(msg.body || '{}');
      window.__wifiFetchCount++;
      window.__wifiFetchPaths.push(req.path);
      if (window.__wifiMode === 'ble') {
        window.__wifi = Object.assign({}, window.__wifi, {reachable:false, error:'模拟 WiFi 断开'});
        return {ok:true, via:'ble', wifi: window.__wifi};
      }
      if (window.__wifiMode === 'http-error') return {ok:false, error:'auth-required', wifi: window.__wifi};
      return {ok:true, via:'wifi', data:{profileName:'mock', ok:true}, wifi: window.__wifi};
    }
    if (path.startsWith('/b/')) { window.__bleCount++; return {ok:false, error:'BLE is not available in this browser smoke test'}; }
    return {ok:true};
  }}}};
})();
'''


def main():
    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=CHROME, headless=True)
        page = browser.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=3, is_mobile=True)
        errors = []
        page.on('pageerror', lambda err: errors.append(str(err)))
        page.add_init_script(INIT)
        if V99.exists():
            page.route('http://127.0.0.1:8080/', lambda route: route.fulfill(status=200, content_type='text/html; charset=utf-8', body=V99.read_bytes()))
        page.goto(HTML)
        page.wait_for_timeout(2500)

        assert page.locator('#p4wifiDetail').count() == 1, 'WiFi UI row missing'
        detail = page.locator('#p4wifiDetail').inner_text()
        print('wifi detail:', detail)
        assert '可用' in detail, 'WiFi probe state was not rendered'
        print('wifi fetch count:', page.evaluate('window.__wifiFetchCount'), 'ble count:', page.evaluate('window.__bleCount'))
        print('tabs:', page.locator('.tab').all_inner_texts())

        # UI editor toggles and applies a host
        page.locator('#p4wifiToggle').click()
        assert page.locator('#p4wifiEditor').is_visible(), 'WiFi editor did not open'
        page.locator('#p4wifiHost').fill('192.168.4.1')
        page.locator('#p4wifiApply').click()
        page.wait_for_timeout(300)
        assert page.evaluate('window.__wifiSetHosts').pop() == '192.168.4.1', 'set-host not sent'

        # Refactored bridgeFetch must prefer WiFi while connected
        before_ble = page.evaluate('window.__bleCount')
        before_wifi = page.evaluate('window.__wifiFetchCount')
        bridged = page.evaluate("bridgeFetch('/api/profile/status')")
        assert isinstance(bridged, dict) and bridged.get('profileName') == 'mock', 'bridgeFetch WiFi response wrong'
        assert page.evaluate('window.__wifiFetchCount') > before_wifi, 'bridgeFetch did not use WiFi'
        assert page.evaluate('window.__bleCount') == before_ble, 'bridgeFetch unexpectedly used BLE while WiFi reachable'

        # Transport failure -> the original BLE route is used exactly once
        page.evaluate("window.__wifiMode = 'ble'")
        before_ble = page.evaluate('window.__bleCount')
        try:
            page.evaluate("bridgeFetch('/api/profile/status')")
        except Exception:
            pass
        page.wait_for_timeout(200)
        assert page.evaluate('window.__bleCount') >= before_ble + 1, 'BLE fallback was not used after via:ble'

        # Probe true again, then an HTTP error must NOT fall back to BLE
        page.evaluate("window.__wifiMode = 'wifi'")
        page.evaluate('p4wifiProbe()')
        page.wait_for_function("document.getElementById('p4wifiDetail').textContent.includes('可用')", timeout=3000)
        page.evaluate("window.__wifiMode = 'http-error'")
        before_ble = page.evaluate('window.__bleCount')
        try:
            page.evaluate("bridgeFetch('/api/profile/status')")
        except Exception:
            pass
        page.wait_for_timeout(200)
        assert page.evaluate('window.__bleCount') == before_ble, 'HTTP error incorrectly fell back to BLE'
        page.evaluate("window.__wifiMode = 'wifi'")

        # Cluster data APIs go through the same WiFi-first bridge (cluster UI untouched)
        before_ble = page.evaluate('window.__bleCount')
        before_wifi = page.evaluate('window.__wifiFetchCount')
        page.evaluate("Promise.all([bridgeGet('/api/nag/stats'), bridgeGet('/api/snapshot?groups=home-fast'), bridgeGet('/api/preheat/stats')])")
        assert page.evaluate('window.__wifiFetchCount') == before_wifi + 3, 'cluster APIs did not use WiFi'
        assert page.evaluate('window.__bleCount') == before_ble, 'cluster APIs unexpectedly used BLE'

        # Web-only firmware features: the in-app firmware dashboard entry and iframe overlay
        page.locator('[data-tab="net"]').click()
        page.wait_for_timeout(200)
        assert page.locator('#p4fwCard').is_visible(), 'firmware web card missing'
        page.locator('#p4fwCard').screenshot(path=str(ROOT / 'docs' / 'patched-web-features-card.png'))
        if V99.exists():
            page.evaluate("p4wifiState.host = '127.0.0.1:8080'")
            page.locator('#p4fwOpen').click()
            page.wait_for_timeout(300)
            assert page.locator('#p4fwOverlay').is_visible(), 'firmware dashboard overlay did not open'
            assert page.locator('#p4fwFrame').get_attribute('src') == 'http://127.0.0.1:8080/', 'dashboard URL uses wrong host'
            frame = page.frame_locator('#p4fwFrame')
            frame.locator('#bottomNav .navbtn').first.wait_for(timeout=5000)
            assert frame.locator('#bottomNav .navbtn').count() == 6, 'v99 dashboard tabs did not load in iframe'
            print('firmware dashboard nav:', frame.locator('#bottomNav').inner_text().replace('\n',' | '))
            print('iframe innerWidth', frame.locator('body').evaluate('(b)=>window.innerWidth'), 'docW', frame.locator('body').evaluate('(b)=>document.documentElement.scrollWidth'), 'app', frame.locator('body').evaluate('(b)=>{const a=document.querySelector(".app");return a?JSON.stringify(a.getBoundingClientRect()):null}'))
            page.locator('#p4fwClose').click()
            page.wait_for_timeout(100)
            assert not page.locator('#p4fwOverlay').is_visible(), 'firmware dashboard overlay did not close'
        else:
            print('SKIP v99 dashboard iframe check (fixture not found)')

        # Original navigation still intact
        page.locator('[data-tab="device"]').click()
        page.wait_for_timeout(200)
        assert page.locator('#p-device').is_visible(), 'device tab navigation broken'
        page.locator('[data-tab="home"]').click()
        page.wait_for_timeout(200)

        # README screenshots (headless Chromium rendering of the patched page)
        docs = ROOT / 'docs'
        docs.mkdir(exist_ok=True)
        if page.locator('#p4wifiEditor').is_visible():
            page.screenshot(path=str(docs / 'patched-wifi-settings.png'))
            page.locator('#p4wifiToggle').click()
            page.wait_for_timeout(150)
        page.screenshot(path=str(docs / 'patched-home.png'))
        page.screenshot(path=str(ROOT / 'tests' / 'page-smoke.png'))

        print('page errors:', len(errors))
        for e in errors[:10]: print('  ', e[:200])
        browser.close()
        # JS errors from missing endpoints should not include our new handlers.
        fatal = [e for e in errors if 'p4wifi' in e or 'wifi/fetch' in e or 'Unexpected' in e]
        if fatal:
            print('FATAL', fatal)
            sys.exit(1)
        print('PAGE_SMOKE_OK')

if __name__ == '__main__':
    main()
