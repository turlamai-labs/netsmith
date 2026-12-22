'use strict';

// Netsmith workbench shell (mirrors design/prototype/). The Ports view
// runs the scan use case through the engine route; the three other tools
// are honest placeholders until their phase lands (no fake controls).
//
// Bootstrap query for agents and the acceptance script (verify.rkt):
//   index.html?scan=1&host=127.0.0.1&ports=55555
// performs exactly the Scan button's action once on load.
//
// Native feel: the window title bar owns the product name, so the page
// never repeats it. The theme follows the system unless the user pins
// one; a pinned theme is mirrored to the native window chrome so the
// title bar and the content never disagree.

var lang = ((navigator.language || 'en').toLowerCase().indexOf('zh') === 0)
  ? 'zh' : 'en';
var S = {};

function t(key) { return S[key] || key; }

function fmt(text, args) {
  return text.replace(/~a/g, function () { return args.length ? String(args.shift()) : ''; });
}

var $ = function (id) { return document.getElementById(id); };

// ---- theme (system by default; a user choice is pinned and mirrored to
// the native window chrome) -----------------------------------------------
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

function mirrorAppearance(mode) {
  if (glaze.api && glaze.api.appSetAppearance) glaze.api.appSetAppearance({ mode: mode });
}

function applyTheme(choice) {
  var root = document.documentElement;
  if (choice) root.setAttribute('data-theme', choice); else root.removeAttribute('data-theme');
  try {
    if (choice) localStorage.setItem('netsmith-theme', choice);
    else localStorage.removeItem('netsmith-theme');
  } catch (e) {}
  syncThemeIcons();
  mirrorAppearance(choice || 'system');
}

(function initTheme() {
  var stored = null;
  try { stored = localStorage.getItem('netsmith-theme'); } catch (e) {}
  if (stored === 'light' || stored === 'dark') {
    document.documentElement.setAttribute('data-theme', stored);
    mirrorAppearance(stored);
  }
  syncThemeIcons();
  darkQuery.addEventListener('change', syncThemeIcons);
  $('themeToggle').addEventListener('click', function () {
    applyTheme(effectiveDark() ? 'light' : 'dark');
  });
})();

// ---- navigation -----------------------------------------------------------
function show(view) {
  $('viewPorts').hidden = view !== 'ports';
  $('viewPlanned').hidden = view === 'ports';
  $('navPorts').setAttribute('aria-current', view === 'ports' ? 'page' : 'false');
  $('navServers').setAttribute('aria-current', view === 'servers' ? 'page' : 'false');
  $('navEndpoints').setAttribute('aria-current', view === 'endpoints' ? 'page' : 'false');
  $('navAddresses').setAttribute('aria-current', view === 'addresses' ? 'page' : 'false');
  if (view !== 'ports') {
    $('plannedHead').textContent = t('nav-' + view);
    $('plannedNote').textContent = t('note-planned');
  }
}

function bindNav(id, view) {
  $(id).addEventListener('click', function () { show(view); });
}

// ---- scan ------------------------------------------------------------------
var scanning = false;

function setStatus(text, isError) {
  var el = $('scanStatus');
  el.textContent = text || '';
  el.classList.toggle('error', !!isError);
}

function statePill(state) {
  var label = t('state-' + state);
  return '<span class="pill ' + state + '">' + label + '</span>';
}

// Well-known service names for the result table; unknown ports show an
// em dash so the column never lies.
var SERVICES = { 21: 'ftp', 22: 'ssh', 23: 'telnet', 25: 'smtp', 53: 'dns', 69: 'tftp',
  80: 'http', 110: 'pop3', 143: 'imap', 443: 'https', 445: 'smb', 587: 'submission',
  993: 'imaps', 995: 'pop3s', 3306: 'mysql', 3389: 'rdp', 5432: 'postgres', 8080: 'http-alt' };

function renderResult(doc) {
  var body = $('resultBody');
  body.textContent = '';
  var frag = document.createDocumentFragment();
  doc.ports.forEach(function (row) {
    var tr = document.createElement('tr');
    var tdPort = document.createElement('td');
    tdPort.className = 'num c-port';
    tdPort.textContent = String(row.port);
    var tdSvc = document.createElement('td');
    tdSvc.className = 'mono c-svc';
    tdSvc.textContent = SERVICES[row.port] || '—';
    var tdState = document.createElement('td');
    tdState.className = 'c-state';
    tdState.innerHTML = statePill(row.state);
    tr.appendChild(tdPort); tr.appendChild(tdSvc); tr.appendChild(tdState);
    frag.appendChild(tr);
  });
  body.appendChild(frag);
  $('resultHead').textContent = doc.host;
  $('rOpen').textContent = String(doc.open);
  $('rClosed').textContent = String(doc.closed);
  $('rFiltered').textContent = String(doc.filtered);
  $('rMs').textContent = String(doc.durationMs);
  $('resultPanel').hidden = false;
}

function runScan(host, ports, timeoutMs, concurrency) {
  if (scanning) return Promise.resolve();
  scanning = true;
  $('scanBtn').disabled = true;
  setStatus(fmt(t('scan-running'), [ports, host]));
  return glaze.api.scanRun({
    host: host, ports: ports, timeoutMs: timeoutMs, concurrency: concurrency, lang: lang
  }).then(function (doc) {
    if (doc && doc.ok === false) {
      setStatus(doc.message || t('err-internal'), true);
    } else {
      renderResult(doc);
      setStatus(fmt(t('st-scan-done'), [doc.total, doc.open, doc.durationMs]));
    }
  }).catch(function (e) {
    setStatus(t('err-internal') + (e && e.message ? ': ' + e.message : ''), true);
  }).then(function () {
    scanning = false;
    $('scanBtn').disabled = false;
  });
}

function onScanSubmit(e) {
  e.preventDefault();
  var host = $('scanHost').value.trim();
  var ports = $('scanPorts').value.trim();
  var timeout = parseInt($('scanTimeout').value, 10);
  var concurrency = parseInt($('scanConcurrency').value, 10);
  if (!host) {
    $('scanHost').setAttribute('aria-invalid', 'true');
    setStatus(t('scan-idle'), true);
    $('scanHost').focus();
    return;
  }
  $('scanHost').removeAttribute('aria-invalid');
  if (!ports) { ports = 'common'; $('scanPorts').value = ports; }
  // A closed loopback port on Windows takes ~2 s to refuse; the default
  // timeout stays above that so "closed" is not reported as "filtered".
  if (isNaN(timeout) || timeout < 1) timeout = 3000;
  if (isNaN(concurrency) || concurrency < 1) concurrency = 64;
  runScan(host, ports, timeout, concurrency);
}

function scanRequested() {
  try {
    var q = new URLSearchParams(window.location.search);
    var view = q.get('view');
    if (view === 'servers' || view === 'endpoints' || view === 'addresses') show(view);
    if (q.get('scan') !== '1') return null;
    return { host: q.get('host') || '127.0.0.1', ports: q.get('ports') || 'common' };
  } catch (e) { return null; }
}

// ---- language --------------------------------------------------------------
// The sidebar button flips zh/en at runtime and refetches the strings.
function loadStrings() {
  return glaze.api.i18nStrings({ lang: lang }).then(function (strings) {
    S = strings || {};
    document.documentElement.lang = lang === 'zh' ? 'zh-CN' : 'en';
    document.title = t('app-name');
    $('navServersLabel').textContent = t('nav-servers');
    $('navEndpointsLabel').textContent = t('nav-endpoints');
    $('navPortsLabel').textContent = t('nav-ports');
    $('navAddressesLabel').textContent = t('nav-addresses');
    $('tabScan').textContent = t('tab-scan');
    $('tabLocalPorts').textContent = t('tab-local-ports');
    $('tabLocalPortsNote').textContent = t('note-local-ports');
    $('scanHead').textContent = t('tab-scan');
    $('lblHost').textContent = t('lbl-host');
    $('lblPorts').textContent = t('lbl-ports');
    $('lblTimeout').textContent = t('lbl-timeout');
    $('lblConcurrency').textContent = t('lbl-concurrency');
    $('scanBtn').textContent = t('btn-scan');
    $('colPort').textContent = t('col-port');
    $('colService').textContent = t('col-service');
    $('colState').textContent = t('col-state');
    $('lblOpen').textContent = t('summary-open');
    $('lblClosed').textContent = t('summary-closed');
    $('lblFiltered').textContent = t('summary-filtered');
    $('statusBar').textContent = t('st-ready');
    $('themeToggle').setAttribute('aria-label', t('lbl-theme'));
    $('themeToggle').title = t('lbl-theme');
    // The language button shows the language you would switch to.
    $('langToggle').textContent = lang === 'zh' ? 'EN' : '中文';
    $('langToggle').setAttribute('aria-label', t('lbl-language'));
    if (!$('viewPlanned').hidden) {
      var current = document.querySelector('.nav-item[aria-current="page"]');
      if (current) show(current.id.replace('nav', '').toLowerCase());
    }
  });
}

$('langToggle').addEventListener('click', function () {
  lang = lang === 'zh' ? 'en' : 'zh';
  loadStrings().catch(function (e) {
    setStatus(t('err-internal') + (e && e.message ? ': ' + e.message : ''), true);
  });
});

// ---- boot -------------------------------------------------------------------
Promise.all([
  loadStrings(),
  glaze.api.appMeta({ lang: lang }),
  glaze.api.health({})
]).then(function () {
  setStatus(t('scan-idle'));
  bindNav('navServers', 'servers');
  bindNav('navEndpoints', 'endpoints');
  bindNav('navPorts', 'ports');
  bindNav('navAddresses', 'addresses');
  $('scanForm').addEventListener('submit', onScanSubmit);
  $('scanHost').focus();
  var req = scanRequested();
  if (req) {
    $('scanHost').value = req.host;
    $('scanPorts').value = req.ports;
    runScan(req.host, req.ports, 3000, 64);
  }
}).catch(function (e) {
  setStatus(t('err-internal') + (e && e.message ? ': ' + e.message : ''), true);
});
