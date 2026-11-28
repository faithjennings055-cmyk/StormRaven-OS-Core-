/* StormRaven OS: Ymir Edition — Interactive RunicSys & RavenNest Virtual Server Controller */
(function () {
  'use strict';

  var nodesMeta = {
    ravencore: {
      name: 'RavenCore',
      role: 'Primary Hybrid Kernel & Bifrost Orchestrator',
      realm: 'ASGARD / MIDGARD',
      cmd: 'odin telemetry',
      specs: 'Ring-0 Ymir Link · 32 vCPU · Port :8787 Active'
    },
    ymirvault: {
      name: 'YmirVault',
      role: 'Ring-0 Buddy/SLAB Deterministic Memory & Cold Vault',
      realm: 'NIFLHEIM / SVARTALFHEIM',
      cmd: 'odin heimdall_scan',
      specs: '0.0% Fragmentation · RSA-4096 Sealed · 1% Margin Locked'
    },
    frostvault: {
      name: 'FrostVault',
      role: 'Encrypted PKCS#12 (luci.p12) & Sovereign Key Escrow',
      realm: 'ALFHEIM',
      cmd: 'odin check_ip',
      specs: 'mTLS Enforced · Luci Hardware Key AUTHORIZED'
    },
    frostmine: {
      name: 'FrostMine',
      role: 'Akashic Records Forensic Telemetry Harvester',
      realm: 'JOTUNHEIM',
      cmd: 'evaluate',
      specs: 'SHA-256 Chain-of-Custody · Live Stream Active'
    },
    echoshell: {
      name: 'EchoShell',
      role: 'Autonomous Runic Command & Remote Bridge Terminal',
      realm: 'HELHEIM / VANAHEIM',
      cmd: 'odin freya_think',
      specs: 'Heimdall Whitelist Gate · Zero-Trust SSH Ready'
    }
  };

  function cubeSvg(size, highlight) {
    var stroke = highlight ? '#ffffff' : '#7dd3fc';
    var topFill = highlight ? 'rgba(125,211,252,0.55)' : 'rgba(56,189,248,0.32)';
    var leftFill = 'rgba(14,116,144,0.45)';
    var rightFill = 'rgba(3,105,161,0.55)';
    return (
      '<svg width="' + size + '" height="' + size + '" viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg">' +
      '<polygon points="32,6 58,20 32,34 6,20" fill="' + topFill + '" stroke="' + stroke + '" stroke-width="1.6"/>' +
      '<polygon points="6,20 32,34 32,58 6,44" fill="' + leftFill + '" stroke="' + stroke + '" stroke-width="1.5"/>' +
      '<polygon points="32,34 58,20 58,44 32,58" fill="' + rightFill + '" stroke="' + stroke + '" stroke-width="1.5"/>' +
      '<circle cx="32" cy="20" r="4" fill="#e0f2fe" />' +
      '<circle cx="19" cy="36" r="2.2" fill="#7dd3fc" />' +
      '<circle cx="45" cy="36" r="2.2" fill="#7dd3fc" />' +
      '</svg>'
    );
  }

  function updateYmirTelemetry(cpu, ram) {
    var forgeBar = document.getElementById('ymirBarForge');
    var cpuBar = document.getElementById('ymirBarCpu');
    var memBar = document.getElementById('ymirBarMem');
    var diskBar = document.getElementById('ymirBarDisk');
    var coreText = document.getElementById('ymirReactorPct');

    var c = Math.max(8, Math.min(99, Math.round(Number(cpu) || 50)));
    var m = Math.max(12, Math.min(99, Math.round(Number(ram) || 56)));
    var f = 88;
    var d = 28;

    if (forgeBar) forgeBar.style.width = f + '%';
    if (cpuBar) cpuBar.style.width = c + '%';
    if (memBar) memBar.style.width = m + '%';
    if (diskBar) diskBar.style.width = d + '%';

    var cpuVal = document.getElementById('ymirValCpu');
    var memVal = document.getElementById('ymirValMem');
    if (cpuVal) cpuVal.textContent = c + '%';
    if (memVal) memVal.textContent = m + '%';
    if (coreText) coreText.textContent = f + '%';
  }

  function runYmirAction(label, cmd, detailText) {
    var readout = document.getElementById('ymirCmdReadout');
    if (readout) {
      readout.textContent = '❯ [' + label + '] Dispatching "' + cmd + '" to StormRaven Kernel & Bridge…';
    }
    fetch('/command', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ command: cmd, source: 'ymir-hud', ts: new Date().toISOString() })
    })
      .then(function (r) { return r.json(); })
      .then(function (res) {
        var data = (res && res.result) || (res && res.data && res.data.result) || res;
        if (data && data.telemetry) {
          updateYmirTelemetry(data.telemetry.cpu, data.telemetry.ram);
        }
        if (readout) {
          readout.textContent =
            '[' + label + ' · ACCEPTED]\n' +
            (detailText ? detailText + '\n' : '') +
            JSON.stringify(data, null, 2);
        }
      })
      .catch(function (err) {
        if (readout) readout.textContent = '[' + label + '] Error: ' + err.message;
      });

    // Also enqueue on live hardware bridge so a paired physical PC executes it
    fetch('/bridge/enqueue', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ machineId: 'stormraven', command: cmd })
    }).catch(function () {});
  }

  function initYmirHud() {
    var mapEl = document.getElementById('ymirRavenNestMap');
    if (!mapEl) return;

    // Render 3D Isometric Cube Icons into the 5 RavenNest nodes
    document.querySelectorAll('.ymir-iso-node').forEach(function (btn) {
      var id = btn.getAttribute('data-node');
      var iconBox = btn.querySelector('.ymir-iso-cube');
      var isCenter = id === 'ymirvault';
      if (iconBox) iconBox.innerHTML = cubeSvg(isCenter ? 68 : 52, isCenter);

      btn.addEventListener('click', function () {
        document.querySelectorAll('.ymir-iso-node').forEach(function (b) { b.classList.remove('active'); });
        btn.classList.add('active');
        var meta = nodesMeta[id] || nodesMeta.ymirvault;
        var infoEl = document.getElementById('ymirNodeFooter');
        if (infoEl) {
          infoEl.textContent = '● ' + meta.name + ' (' + meta.realm + ') — ' + meta.specs;
        }
        runYmirAction('RavenNest::' + meta.name, meta.cmd, meta.role + ' · ' + meta.specs);
      });
    });

    // Wire the 4 Runic Command Console triggers (fehu, algiz, isa, raido)
    document.querySelectorAll('.ymir-rune-cmd-btn').forEach(function (btn) {
      btn.addEventListener('click', function () {
        document.querySelectorAll('.ymir-rune-cmd-btn').forEach(function (b) { b.classList.remove('active'); });
        btn.classList.add('active');
        var rune = btn.getAttribute('data-rune');
        var cmd = btn.getAttribute('data-cmd');
        var desc = btn.getAttribute('data-desc');
        runYmirAction('RUNE::' + rune.toUpperCase(), cmd, desc);
      });
    });

    // Wire the 4 RunicSys Module buttons (bottom-left of Kernel Forge Status)
    document.querySelectorAll('.ymir-rune-tile').forEach(function (tile) {
      tile.addEventListener('click', function () {
        document.querySelectorAll('.ymir-rune-tile').forEach(function (t) { t.classList.remove('active'); });
        tile.classList.add('active');
        var mod = tile.getAttribute('data-mod');
        var cmd = tile.getAttribute('data-cmd');
        runYmirAction('RunicSys::' + mod, cmd, 'Kernel Forge RunicSys Module [' + mod + '] engaged.');
      });
    });

    // Wire Reactor Dial click
    var dial = document.getElementById('ymirReactorDial');
    if (dial) {
      dial.addEventListener('click', function () {
        runYmirAction('Ymir::CorePulse', 'odin telemetry', 'Ring-0 Ymir Buddy/SLAB Reactor Pulse synchronized.');
      });
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initYmirHud);
  } else {
    initYmirHud();
  }
})();
