'use strict';

// Netsmith prototype shell — fixture-driven and offline. It demonstrates
// the interaction contract for the four first-phase tools (file servers,
// endpoints, port scan, addresses); nothing here talks to a network.
// Review entry: index.html#servers|#endpoints|#ports|#addresses, ?lang=en,
// theme toggle. Tokens live in shared.css only.

var lang = 'zh';
var $ = function (id) { return document.getElementById(id); };
var T = {
  'st-scan-running': ['正在扫描 ~a 个端口（~a）…', 'Scanning ~a ports on ~a…'],
  'st-scan-done': ['扫描完成：~a 个端口，~a 个开放，用时 ~a ms', 'Scan finished: ~a ports, ~a open, ~a ms'],
  'st-srv-start': ['服务 ~a 已启动', 'Service ~a started'],
  'st-srv-stop': ['服务 ~a 已停止', 'Service ~a stopped'],
  'st-srv-added': ['已添加服务 ~a，点“启动”开始监听', 'Added service ~a — press Start to listen'],
  'st-srv-dup': ['这个端口上已有同类服务', 'A service of this kind already uses that port'],
  'st-ep-open-srv': ['端点已打开，监听 ~a', 'Endpoint opened, listening on ~a'],
  'st-ep-open-cli': ['端点已打开，连接到 ~a', 'Endpoint opened, connected to ~a'],
  'st-ep-close': ['端点已关闭', 'Endpoint closed'],
  'st-ep-bad': ['地址要写成 主机:端口，例如 0.0.0.0:9000', 'Write the address as host:port, for example 0.0.0.0:9000'],
  'st-sent': ['已发送 ~a 字节', 'Sent ~a bytes'],
  'st-copied': ['命令已复制', 'Command copied'],
  'acc-rw': ['读写', 'Read + write'], 'acc-ro': ['只读', 'Read only'],
  'state-running': ['运行中', 'Running'], 'state-stopped': ['已停止', 'Stopped'],
  'state-open': ['开放', 'Open'], 'state-closed': ['关闭', 'Closed'], 'state-filtered': ['无响应', 'Filtered'],
  'state-up': ['已连接', 'Connected'], 'state-down': ['未连接', 'Disconnected'],
  'ep-closed': ['未打开', 'Closed'], 'ep-listening': ['监听中', 'Listening'], 'ep-connected': ['已连接', 'Connected'],
  'btn-start': ['启动', 'Start'], 'btn-stop': ['停止', 'Stop'],
  'addr-add': ['添加地址', 'Add address'],
  'ev-rrq': ['RRQ u-boot.bin', 'RRQ u-boot.bin'],
  'ev-ack': ['ACK 块 1', 'ACK block 1'],
  'ev-data': ['DATA 块 ~a · ~a B', 'DATA block ~a · ~a B'],
  'ev-wrq-denied': ['WRQ log.txt · 写入被拒绝：服务为只读', 'WRQ log.txt · write denied: service is read-only'],
  'ev-error': ['ERROR 2 · Access violation', 'ERROR 2 · Access violation'],
  'ev-timeout': ['对端超时，已重传 3 次后放弃', 'Peer timed out; gave up after 3 retransmits'],
  'ev-connected': ['设备已连接', 'Device connected'],
  'ev-frame': ['AT+VER?\\r\\n', 'AT+VER?\\r\\n'],
  'ev-reply': ['VER=2.3.1\\r\\n', 'VER=2.3.1\\r\\n']
};
function t(key, args) {
  var s = (T[key] || [key, key])[lang === 'zh' ? 0 : 1];
  (args || []).forEach(function (a) { s = s.replace('~a', String(a)); });
  return s;
}
function fmtBytes(n) {
  if (n < 1024) return n + ' B';
  if (n < 1048576) return (n / 1024).toFixed(1) + ' KiB';
  return (n / 1048576).toFixed(1) + ' MiB';
}
function now() {
  var d = new Date();
  var p = function (n) { return (n < 10 ? '0' : '') + n; };
  return p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds()) + '.' + String(d.getMilliseconds()).padStart(3, '0');
}
// Action feedback lands in the status line of the view it belongs to, never in a window-wide bar.
var STATUS_LINES = { servers: 'serversStatus', endpoints: 'endpointsStatus', ports: 'scanStatus', addresses: 'addressesStatus' };
function setStatus(text) { $(STATUS_LINES[view] || 'scanStatus').textContent = text; }
function el(tag, cls, text) {
  var e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
}
function pill(state, label) {
  var p = el('span', 'pill ' + state);
  p.appendChild(document.createTextNode(label));
  return p;
}

// ---- language --------------------------------------------------------------
function applyLang() {
  document.documentElement.lang = lang === 'zh' ? 'zh-CN' : 'en';
  document.querySelectorAll('[data-zh]').forEach(function (e) {
    e.textContent = e.getAttribute(lang === 'zh' ? 'data-zh' : 'data-en');
  });
  $('langToggle').textContent = lang === 'zh' ? 'EN' : '中文';
  $('themeToggle').setAttribute('aria-label', lang === 'zh' ? '切换浅色/深色外观' : 'Switch light/dark appearance');
  $('protoNote').textContent = lang === 'zh' ? '原型 · 固定样例数据' : 'Prototype · fixture data';
  renderServers(); renderServerEvents(); renderAddresses(); renderEpState();
}
$('langToggle').addEventListener('click', function () {
  lang = lang === 'zh' ? 'en' : 'zh'; applyLang();
});

// ---- theme (system by default; a user choice pins data-theme) --------------
var darkQuery = window.matchMedia('(prefers-color-scheme: dark)');
function effectiveDark() {
  var pinned = document.documentElement.getAttribute('data-theme');
  return pinned ? pinned === 'dark' : darkQuery.matches;
}
function syncThemeIcons() {
  var dark = effectiveDark();
  $('iconMoon').style.display = dark ? '' : 'none';
  $('iconSun').style.display = dark ? 'none' : '';
}
(function initTheme() {
  var root = document.documentElement;
  var stored = null;
  try { stored = localStorage.getItem('netsmith-proto-theme'); } catch (e) {}
  if (stored === 'light' || stored === 'dark') root.setAttribute('data-theme', stored);
  syncThemeIcons();
  darkQuery.addEventListener('change', syncThemeIcons);
  $('themeToggle').addEventListener('click', function () {
    var next = effectiveDark() ? 'light' : 'dark';
    root.setAttribute('data-theme', next);
    try { localStorage.setItem('netsmith-proto-theme', next); } catch (e) {}
    syncThemeIcons();
  });
})();

// ---- navigation ----------------------------------------------------------------
var VIEWS = ['servers', 'endpoints', 'ports', 'addresses'];
function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1); }
function show(view) {
  if (VIEWS.indexOf(view) < 0) view = 'servers';
  VIEWS.forEach(function (v) {
    var link = $('nav' + cap(v));
    if (v === view) link.setAttribute('aria-current', 'page'); else link.removeAttribute('aria-current');
    $('view' + cap(v)).hidden = v !== view;
  });
  if (location.hash !== '#' + view) history.replaceState(null, '', '#' + view);
}
VIEWS.forEach(function (v) {
  $('nav' + cap(v)).addEventListener('click', function (e) { e.preventDefault(); show(v); });
});
// Review entry: switching the hash alone (same document) also switches views.
window.addEventListener('hashchange', function () { show((location.hash || '#servers').slice(1)); });

// ---- file servers ---------------------------------------------------------------
var servers = [
  { id: 'tftp-69', kind: 'tftp', port: 69, root: 'D:\\board-images', acc: 'rw', running: true },
  { id: 'ftp-21', kind: 'ftp', port: 21, root: 'D:\\board-images', acc: 'ro', running: false }
];
var selectedServer = 'tftp-69';
var events = {
  'tftp-69': { dropped: 0, rows: [
    { t: '14:02:11.482', dir: 'in', who: '192.168.1.42:49152', what: 'ev-rrq', ok: true },
    { t: '14:02:11.484', dir: 'out', who: '192.168.1.42:49152', what: 'ev-data', args: [1, 512], ok: true },
    { t: '14:02:11.610', dir: 'in', who: '192.168.1.42:49152', what: 'ev-ack', ok: true },
    { t: '14:02:11.611', dir: 'out', who: '192.168.1.42:49152', what: 'ev-data', args: [2, 512], ok: true },
    { t: '14:02:14.980', dir: 'in', who: '192.168.1.42:49152', what: 'ev-wrq-denied', ok: false },
    { t: '14:02:15.000', dir: 'out', who: '192.168.1.42:49152', what: 'ev-error', ok: false }
  ] },
  'ftp-21': { dropped: 0, rows: [] }
};
function srvName(s) { return (s.kind === 'tftp' ? 'TFTP' : 'FTP') + ' :' + s.port; }
function serverById(id) { return servers.filter(function (s) { return s.id === id; })[0]; }

function renderServers() {
  var body = $('serversBody');
  body.textContent = '';
  servers.forEach(function (s) {
    var tr = document.createElement('tr');
    tr.tabIndex = 0;
    if (s.id === selectedServer) tr.className = 'selected';
    tr.setAttribute('aria-selected', s.id === selectedServer ? 'true' : 'false');
    tr.appendChild(el('td', 'mono', srvName(s)));
    tr.appendChild(el('td', null, s.root));
    tr.appendChild(el('td', null, t(s.acc === 'rw' ? 'acc-rw' : 'acc-ro')));
    var tdState = document.createElement('td');
    tdState.appendChild(pill(s.running ? 'running' : 'stopped', t(s.running ? 'state-running' : 'state-stopped')));
    tr.appendChild(tdState);
    var tdAct = document.createElement('td');
    tdAct.style.textAlign = 'right';
    var b = el('button', 'quiet', t(s.running ? 'btn-stop' : 'btn-start'));
    b.setAttribute('aria-label', t(s.running ? 'btn-stop' : 'btn-start') + ' ' + srvName(s));
    b.addEventListener('click', function (e) {
      e.stopPropagation();
      s.running = !s.running;
      setStatus(t(s.running ? 'st-srv-start' : 'st-srv-stop', [srvName(s)]));
      renderServers(); renderServerEvents();
    });
    tdAct.appendChild(b);
    tr.appendChild(tdAct);
    tr.addEventListener('click', function () { selectedServer = s.id; renderServers(); renderServerEvents(); });
    tr.addEventListener('keydown', function (e) {
      if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); selectedServer = s.id; renderServers(); renderServerEvents(); }
    });
    body.appendChild(tr);
  });
  $('serversCount').textContent = servers.length;
}

function logRow(r, langKeyForWhat) {
  var row = el('div', 'row');
  row.appendChild(el('span', 't', r.t));
  row.appendChild(el('span', 'dir ' + r.dir, r.dir === 'in' ? '←' : '→'));
  row.appendChild(el('span', 'who', r.who));
  row.appendChild(el('span', 'what ' + (r.ok ? 'ok' : 'fail'), langKeyForWhat(r)));
  return row;
}

function renderServerEvents() {
  var s = serverById(selectedServer);
  var panel = $('serverEvents');
  $('serversGrid').classList.toggle('no-detail', !s);
  panel.hidden = !s;
  if (!s) return;
  $('eventsTitle').textContent = t('ev-title', [srvName(s)]);
  $('eventsPill').className = 'pill ' + (s.running ? 'running' : 'stopped');
  $('eventsPill').textContent = t(s.running ? 'state-running' : 'state-stopped');
  var ev = events[s.id];
  var sent = 0, failed = 0;
  ev.rows.forEach(function (r) { if (r.dir === 'out' && r.ok) sent += 512; if (!r.ok) failed++; });
  $('mReq').textContent = String(ev.rows.filter(function (r) { return r.dir === 'in'; }).length);
  $('mBytes').textContent = fmtBytes(sent);
  $('mErr').textContent = String(failed);
  $('mDrop').textContent = String(ev.dropped);
  $('mCursor').textContent = String(ev.rows.length);
  var log = $('eventsLog');
  log.textContent = '';
  ev.rows.forEach(function (r) { log.appendChild(logRow(r, function (x) { return t(x.what, x.args); })); });
  log.scrollTop = log.scrollHeight;
}
T['ev-title'] = ['事件 · ~a', 'Events · ~a'];

$('copyEventsCmd').addEventListener('click', function () {
  var s = serverById(selectedServer);
  var cmd = 'netsmith events --service ' + s.id + ' --cursor 0';
  (navigator.clipboard ? navigator.clipboard.writeText(cmd) : Promise.reject()).then(
    function () { setStatus(t('st-copied') + ': ' + cmd); },
    function () { setStatus(cmd); });
});

$('addServerForm').addEventListener('submit', function (e) {
  e.preventDefault();
  var kind = $('srvKind').value, port = parseInt($('srvPort').value, 10);
  var root = $('srvRoot').value.trim(), acc = $('srvPerm').value;
  if (!port || port < 1 || port > 65535) { $('srvPort').setAttribute('aria-invalid', 'true'); $('srvPort').focus(); return; }
  $('srvPort').removeAttribute('aria-invalid');
  var dup = servers.some(function (s) { return s.kind === kind && s.port === port; });
  if (dup) { setStatus(t('st-srv-dup')); return; }
  var id = kind + '-' + port;
  servers.push({ id: id, kind: kind, port: port, root: root, acc: acc, running: false });
  events[id] = { dropped: 0, rows: [] };
  selectedServer = id;
  setStatus(t('st-srv-added', [(kind === 'tftp' ? 'TFTP' : 'FTP') + ' :' + port]));
  $('srvPort').value = '';
  renderServers(); renderServerEvents();
});

// ---- endpoints --------------------------------------------------------------------
var ep = { proto: 'tcp', role: 'server', open: false, frame: 'raw', inFrames: 0, inBytes: 0, outFrames: 0, outBytes: 0, dropped: 0, timer: null };
function segInit(id, onChange) {
  var seg = $(id);
  seg.querySelectorAll('button').forEach(function (b, i) {
    b.addEventListener('click', function () {
      seg.querySelectorAll('button').forEach(function (x) { x.setAttribute('aria-selected', 'false'); });
      b.setAttribute('aria-selected', 'true');
      onChange(i);
    });
  });
}
segInit('epProto', function (i) { ep.proto = i ? 'udp' : 'tcp'; });
segInit('epRole', function (i) {
  ep.role = i ? 'client' : 'server';
  $('epAddrLbl').textContent = lang === 'zh' ? (i ? '目标地址' : '监听地址') : (i ? 'Peer address' : 'Bind address');
  $('epAddr').value = i ? '192.168.1.42:23' : '0.0.0.0:9000';
});
segInit('sendMode', function (i) { ep.sendHex = !!i; });

function renderEpState() {
  var p = $('epState');
  p.className = 'pill ' + (ep.open ? (ep.role === 'server' ? 'running' : 'open') : '');
  p.textContent = t(!ep.open ? 'ep-closed' : (ep.role === 'server' ? 'ep-listening' : 'ep-connected'));
  $('epOpenBtn').textContent = t(!ep.open ? 'ep-open' : 'ep-close');
  $('sendPanel').hidden = !ep.open;
}
T['ep-open'] = ['打开', 'Open']; T['ep-close'] = ['关闭', 'Close'];

function exchangeRow(dir, what) {
  var empty = $('exchangeEmpty');
  if (empty) empty.remove();
  var row = el('div', 'row');
  row.appendChild(el('span', 't', now()));
  row.appendChild(el('span', 'dir ' + dir, dir === 'in' ? '←' : '→'));
  row.appendChild(el('span', 'who', $('epAddr').value));
  row.appendChild(el('span', 'what ' + (ep.hex ? '' : 'ok'), what));
  var log = $('exchangeLog');
  log.appendChild(row);
  if (log.childNodes.length > 500) { log.removeChild(log.firstChild); ep.dropped++; }
  $('xIn').textContent = String(ep.inFrames); $('xInB').textContent = fmtBytes(ep.inBytes);
  $('xOut').textContent = String(ep.outFrames); $('xOutB').textContent = fmtBytes(ep.outBytes);
  $('xDrop').textContent = String(ep.dropped);
  log.scrollTop = log.scrollHeight;
}

$('openForm').addEventListener('submit', function (e) {
  e.preventDefault();
  $('epErr').textContent = '';
  if (ep.open) {
    ep.open = false;
    if (ep.timer) { clearInterval(ep.timer); ep.timer = null; $('sendPeriodic').checked = false; }
    exchangeRow('out', t('st-ep-close'));
    setStatus(t('st-ep-close'));
    renderEpState();
    return;
  }
  var addr = $('epAddr').value.trim();
  if (!/^[^:\s]+:\d{1,5}$/.test(addr)) {
    $('epErr').textContent = t('st-ep-bad');
    $('epAddr').setAttribute('aria-invalid', 'true'); $('epAddr').focus();
    return;
  }
  $('epAddr').removeAttribute('aria-invalid');
  ep.open = true; ep.frame = $('epFrame').value; ep.hex = $('epHex').checked;
  exchangeRow('in', ep.role === 'server' ? t('ev-connected') : t('ev-connected'));
  setStatus(t(ep.role === 'server' ? 'st-ep-open-srv' : 'st-ep-open-cli', [addr]));
  renderEpState();
});
$('epHex').addEventListener('change', function () { ep.hex = this.checked; });

function sendOnce() {
  var text = $('sendText').value;
  var bytes = ep.sendHex ? text.replace(/\s+/g, '').length / 2 : new TextEncoder().encode(text).length;
  ep.outFrames++; ep.outBytes += bytes;
  exchangeRow('out', ep.sendHex ? text : text);
  setStatus(t('st-sent', [bytes]));
  // Fixture peer answers so the round trip is visible.
  setTimeout(function () {
    ep.inFrames++; ep.inBytes += 12;
    exchangeRow('in', t('ev-reply'));
  }, 120);
}
$('sendBtn').addEventListener('click', sendOnce);
$('sendPeriodic').addEventListener('change', function () {
  if (this.checked) {
    var ms = Math.max(50, parseInt($('sendEvery').value, 10) || 1000);
    sendOnce();
    ep.timer = setInterval(sendOnce, ms);
  } else if (ep.timer) { clearInterval(ep.timer); ep.timer = null; }
});

// ---- port scan ----------------------------------------------------------------------
var scanTimer = null;
var SERVICES = { 22: 'ssh', 80: 'http', 443: 'https', 445: 'smb', 3389: 'rdp', 8080: 'http-alt' };
$('scanForm').addEventListener('submit', function (e) {
  e.preventDefault();
  if (scanTimer) return;
  var host = $('scanHost').value.trim();
  if (!host) { $('scanHost').setAttribute('aria-invalid', 'true'); $('scanHost').focus(); return; }
  $('scanHost').removeAttribute('aria-invalid');
  var ports = $('scanPorts').value.trim().split(/[,，\s]+/).filter(Boolean).map(Number).filter(function (n) { return n > 0 && n < 65536; });
  $('scanBtn').disabled = true;
  $('scanProgress').hidden = false;
  $('scanProgress').firstElementChild.style.width = '0%';
  $('resultPanel').hidden = true;
  $('resultBody').textContent = '';
  $('resultHead').textContent = host;
  $('rOpen').textContent = $('rClosed').textContent = $('rFiltered').textContent = '0';
  $('scanStatus').textContent = t('st-scan-running', [ports.length, host]);
  var started = Date.now(), i = 0;
  $('resultPanel').hidden = false;
  scanTimer = setInterval(function () {
    if (i >= ports.length) {
      clearInterval(scanTimer); scanTimer = null;
      var ms = Date.now() - started;
      $('rMs').textContent = String(ms);
      $('scanBtn').disabled = false;
      $('scanProgress').hidden = true;
      $('scanStatus').textContent = t('st-scan-done', [ports.length, $('rOpen').textContent, ms]);
      return;
    }
    var port = ports[i++];
    // Fixture: the local loopback answers on 445 and 8080 only; the rest are refused fast.
    var state = (port === 445 || port === 8080) ? 'open' : 'closed';
    var tr = document.createElement('tr');
    tr.appendChild(el('td', 'num', String(port)));
    tr.appendChild(el('td', 'mono c-svc', SERVICES[port] || ''));
    var td = document.createElement('td');
    td.appendChild(pill(state, t('state-' + state)));
    tr.appendChild(td);
    $('resultBody').appendChild(tr);
    $(state === 'open' ? 'rOpen' : 'rClosed').textContent = String(parseInt($(state === 'open' ? 'rOpen' : 'rClosed').textContent, 10) + 1);
    $('scanProgress').firstElementChild.style.width = Math.round(i / ports.length * 100) + '%';
  }, 160);
});

// ---- addresses -------------------------------------------------------------------------
var adapters = [
  { name: '以太网', desc: 'Realtek RTL8168', mac: 'A0:36:9F:12:7C:41', up: true,
    addrs: [['192.168.1.10', '24', 'v4'], ['fe80::a236:9fff:fe12:7c41', '64', 'v6']] },
  { name: 'WLAN', desc: 'Intel Wi-Fi 6 AX201', mac: '8C:C6:81:5B:0D:2E', up: true,
    addrs: [['10.0.0.5', '24', 'v4'], ['fe80::b8c6:81ff:fe5b:d2e', '64', 'v6']] },
  { name: 'Loopback', desc: 'Loopback Pseudo-Interface 1', mac: '—', up: true,
    addrs: [['127.0.0.1', '8', 'v4'], ['::1', '128', 'v6']] }
];
function renderAddresses() {
  var body = $('addrBody');
  body.textContent = '';
  adapters.forEach(function (a) {
    var tr = document.createElement('tr');
    var tdName = el('td', 'wrap');
    tdName.appendChild(el('div', null, lang === 'zh' ? a.name : (a.name === '以太网' ? 'Ethernet' : a.name)));
    tdName.appendChild(el('div', null, a.desc)).style.cssText = 'color:var(--muted);font-size:12px';
    tr.appendChild(tdName);
    tr.appendChild(el('td', 'mono', a.mac));
    var tdAddr = el('td', 'wrap addr');
    a.addrs.forEach(function (p) {
      var line = el('div');
      line.appendChild(document.createTextNode(p[0]));
      line.appendChild(el('span', 'cidr', '/' + p[1]));
      tdAddr.appendChild(line);
    });
    tr.appendChild(tdAddr);
    var tdState = document.createElement('td');
    tdState.appendChild(pill(a.up ? 'running' : 'stopped', t(a.up ? 'state-up' : 'state-down')));
    tr.appendChild(tdState);
    var tdAct = document.createElement('td');
    tdAct.style.textAlign = 'right';
    var b = el('button', 'quiet', t('addr-add'));
    b.title = lang === 'zh' ? '第二期提供，需要管理员权限' : 'Phase 2; needs admin';
    b.disabled = true;
    tdAct.appendChild(b);
    tr.appendChild(tdAct);
    body.appendChild(tr);
  });
}

// ---- keyboard: Escape closes the live detail panel -------------------------------
document.addEventListener('keydown', function (e) {
  if (e.key !== 'Escape') return;
  if (!ep.open) return;
  $('openForm').dispatchEvent(new Event('submit', { cancelable: true }));
});

// ---- boot ------------------------------------------------------------------------------
(function boot() {
  var q = null;
  try { q = new URLSearchParams(location.search); } catch (e) {}
  if (q && q.get('lang') === 'en') lang = 'en';
  // Review entry: ?theme=dark|light pins the theme for reproducible captures.
  if (q && (q.get('theme') === 'light' || q.get('theme') === 'dark')) {
    document.documentElement.setAttribute('data-theme', q.get('theme'));
    var moon = $('iconMoon'), sun = $('iconSun'), dark = q.get('theme') === 'dark';
    moon.style.display = dark ? '' : 'none';
    sun.style.display = dark ? 'none' : '';
  }
  applyLang();
  show((q && q.get('view')) || (location.hash || '#servers').slice(1));
  // Review entry: ?scan=1 runs the fixture scan once so the result state
  // is captured without a click (same affordance as the product's verify).
  if (q && q.get('scan') === '1') $('scanForm').dispatchEvent(new Event('submit', { cancelable: true }));
  // Review entry: ?open=1 opens the fixture endpoint and sends once.
  if (q && q.get('open') === '1') {
    $('openForm').dispatchEvent(new Event('submit', { cancelable: true }));
    setTimeout(function () { sendOnce(); }, 300);
  }
})();
