/* StormRaven OS 4.0.4 — Ymir HUD.
   Rules: real local Bifrost gateway data only; offline/unknown when absent;
   token auth via X-StormRaven-Token, fail-closed; no hardcoded secrets;
   no tile without a verified gateway command or a real link. */
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var LOCAL = 'http://127.0.0.1:8787';
  var defaultOrigin = (function () {
    var h = window.location.hostname || '';
    if (/^https?:$/.test(window.location.protocol) && h &&
        h.indexOf('github.io') === -1 && h.indexOf('.vercel.app') === -1) {
      return window.location.origin; // served by the gateway itself (:3000/:8787)
    }
    return LOCAL; // static host / file: the user's own loopback gateway, nobody else's
  })();

  // Installer token bootstrap: #token=... fragment (never sent to a server).
  // Persist once, strip from the URL. Preserved from the pre-4.0 HUD.
  try {
    var m = /[#&]token=([^&]+)/.exec(window.location.hash || '');
    if (m) {
      localStorage.setItem('sr.gatewayToken', decodeURIComponent(m[1]));
      history.replaceState(null, '', window.location.pathname + window.location.search);
    }
  } catch (e) {}

  function baseUrl() { return (localStorage.getItem('sr.serverUrl') || defaultOrigin).replace(/\/+$/, ''); }
  function token() { return localStorage.getItem('sr.gatewayToken') || ''; }

  function api(path, opts) {
    var headers = { 'Accept': 'application/json' };
    if (token()) headers['X-StormRaven-Token'] = token();
    var o = Object.assign({}, opts || {});
    o.headers = Object.assign(headers, (opts && opts.headers) || {});
    return fetch(baseUrl() + path, o).then(function (r) {
      if (r.status === 401) throw new Error('401 — gateway token missing or invalid. Open Gateway settings and paste the token from the StormRaven machine. Commands fail closed by design.');
      if (!r.ok) throw new Error('HTTP ' + r.status + ' from ' + baseUrl() + path);
      return r.json();
    });
  }

  function show(text) { $('output').textContent = text; }
  function showJson(label, v) { show(label + '\n' + (typeof v === 'string' ? v : JSON.stringify(v, null, 2))); }

  /* ---- telemetry: GET /health only, unknown when unavailable ---- */
  function setUnknown(why) {
    ['tCpu', 'tRam', 'tCores', 'tUptime', 'tBridge'].forEach(function (id) { $(id).textContent = 'unknown'; });
    $('bCpu').style.width = '0'; $('bRam').style.width = '0';
    $('connState').textContent = 'Gateway: offline (' + baseUrl() + ') — ' + why;
    $('connState').className = 'conn bad';
  }
  function pct(v) { return (typeof v === 'number' && isFinite(v)) ? Math.max(0, Math.min(100, v)) : null; }
  function refresh() {
    return api('/health').then(function (s) {
      var t = (s && s.telemetry) || {};
      var cpu = pct(t.cpu), ram = pct(t.ram);
      $('tCpu').textContent = cpu == null ? 'unknown' : cpu + '%';
      $('tRam').textContent = ram == null ? 'unknown' : ram + '%';
      $('bCpu').style.width = (cpu || 0) + '%'; $('bRam').style.width = (ram || 0) + '%';
      $('tCores').textContent = t.cores == null ? 'unknown' : String(t.cores);
      $('tUptime').textContent = s.uptimeSec == null ? 'unknown'
        : Math.floor(s.uptimeSec / 3600) + 'h ' + Math.floor((s.uptimeSec % 3600) / 60) + 'm ' + (s.uptimeSec % 60) + 's';
      $('tBridge').textContent = s.bridgeVersion || 'unknown';
      $('tWhen').textContent = new Date().toLocaleTimeString();
      $('connState').textContent = 'Gateway: online (' + baseUrl() + ')';
      $('connState').className = 'conn ok';
    }).catch(function (e) { setUnknown(e.message); });
  }

  /* ---- verified commands (see stormraven_local_gateway.py handle_command_dict).
     Deliberately excluded: heimdall_scan and war_room (gateway returns hardcoded
     verdicts), vpn_connect/disconnect (gateway only reports status), evaluate /
     tabs / decisions (seeded data), demogorgon awaken/banish/probe and
     attest_enroll (arming traps / enrollment belong in a terminal with intent,
     not a HUD tile), and anything unknown (gateway answers "completed" for
     unknown commands, so this HUD refuses to send them). ---- */
  var ACTIONS = [
    ['ping', 'Ping gateway', 'Bifrost round-trip + telemetry'],
    ['odin_telemetry', 'Odin telemetry', 'Pantheon + system state'],
    ['check_ip', 'Network (Jörmungandr)', 'Host + ip -br a interfaces'],
    ['update_check', 'Check updates', 'stormraven-update --status-json'],
    ['system_update', 'Install updates', 'stormraven-update --apply-json', 'Install all available updates now? This runs the real updater on this machine and can take a while.'],
    ['installer_status', 'Installer status', 'stormraven-installer --status-json'],
    ['vpn_status', 'VPN status', 'stormraven-vpn status'],
    ['vm_status', 'VM status', 'stormraven-vm status'],
    ['forensics_status', 'Forensics (Heketa)', 'stormraven-forensics status'],
    ['demogorgon_status', 'Lynn / Demogorgon', 'Tarpit status, read-only'],
    ['attest_status', 'Attestation scan', 'stormraven-attest scan'],
    ['wsu_status', 'WSU cell status', 'stormraven-wsu status'],
    ['desktop_status', 'Desktop status', 'stormraven-desktop-app status']
  ];
  var REALMS = ['Asgard', 'Midgard', 'Alfheim', 'Vanaheim', 'Jotunheim', 'Svartalfheim', 'Niflheim', 'Muspelheim', 'Helheim'];
  var ALLOWED = {};
  ACTIONS.forEach(function (a) { ALLOWED[a[0]] = a; });
  REALMS.forEach(function (r) { ALLOWED['realm_' + r.toLowerCase()] = ['realm_' + r.toLowerCase(), r + ' theme']; });
  ALLOWED['freya_think'] = ['freya_think', 'Freya'];

  function run(cmd, extra, confirmText) {
    if (!ALLOWED[cmd]) { show('Refused: "' + cmd + '" is not on the HUD allowlist.\nAllowed: ' + Object.keys(ALLOWED).sort().join(', ')); return Promise.resolve(); }
    if (confirmText && !window.confirm(confirmText)) { show(cmd + ': cancelled, nothing run.'); return Promise.resolve(); }
    show('Running ' + cmd + ' …');
    return api('/command', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(Object.assign({ command: cmd, source: 'ymir-hud' }, extra || {}))
    }).then(function (r) {
      showJson(cmd + ' — gateway response:', (r && r.result) || r);
      refresh();
    }).catch(function (e) { show(cmd + ' failed: ' + e.message); });
  }

  ACTIONS.forEach(function (a) {
    var b = document.createElement('button');
    b.type = 'button'; b.className = 'tile';
    b.setAttribute('aria-label', a[1] + ' — ' + a[2]);
    var bold = document.createElement('b'); bold.textContent = a[1];
    var small = document.createElement('small'); small.textContent = a[2];
    b.append(bold, small);
    b.addEventListener('click', function () {
      b.disabled = true;
      run(a[0], null, a[3]).then(function () { b.disabled = false; });
    });
    $('actionGrid').appendChild(b);
  });
  var link = document.createElement('a');
  link.className = 'tile'; link.href = 'https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases';
  link.target = '_blank'; link.rel = 'noopener';
  link.innerHTML = '<b>GitHub releases</b><small>Real release page, new tab</small>';
  $('actionGrid').appendChild(link);

  REALMS.forEach(function (r) {
    var b = document.createElement('button');
    b.type = 'button'; b.textContent = r;
    b.setAttribute('aria-label', 'Apply ' + r + ' realm theme');
    b.addEventListener('click', function () { run('realm_' + r.toLowerCase()); });
    $('realmGrid').appendChild(b);
  });

  Object.keys(ALLOWED).sort().forEach(function (c) {
    var o = document.createElement('option'); o.value = c; $('cmds').appendChild(o);
  });
  $('cmdHelp').textContent = 'Allowed: ' + Object.keys(ALLOWED).sort().join(', ');

  $('refreshBtn').addEventListener('click', refresh);
  $('consoleForm').addEventListener('submit', function (e) {
    e.preventDefault();
    var c = $('consoleInput').value.trim().toLowerCase().replace(/\s+/g, '_');
    var a = ALLOWED[c];
    run(c, null, a && a[3]);
  });
  $('freyaForm').addEventListener('submit', function (e) {
    e.preventDefault();
    run('freya_think', { prompt: $('freyaInput').value.trim() || 'status' });
  });

  var dlg = $('settings');
  $('settingsBtn').addEventListener('click', function () {
    $('serverUrl').value = localStorage.getItem('sr.serverUrl') || '';
    $('gatewayToken').value = '';
    if (dlg.showModal) dlg.showModal(); else dlg.setAttribute('open', '');
  });
  $('settingsForm').addEventListener('submit', function () {
    if (document.activeElement && document.activeElement.value === 'cancel') return;
    var u = $('serverUrl').value.trim();
    if (u) localStorage.setItem('sr.serverUrl', u); else localStorage.removeItem('sr.serverUrl');
    var t = $('gatewayToken').value.trim();
    if (t) localStorage.setItem('sr.gatewayToken', t);
    refresh();
  });

  refresh();
  setInterval(refresh, 15000);
})();
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(function () {});
