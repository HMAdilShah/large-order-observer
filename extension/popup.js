var fields = [
  'popupOnly',
  'enabled',
  'speech',
  'speakFilled',
  'notifications',
  'millionPopup',
  'sound',
  'announceFilled',
  'announceCancelled',
  'announcePartial'
];
var amounts = ['minUsd', 'minFilledUsd', 'popupMinUsd'];
var presets = [0, 100000, 250000, 500000, 1000000, 2000000];
var saveTimer = null;
var walletReady = false;

function ask(message) {
  return chrome.runtime.sendMessage(Object.assign({ source: 'large-order-popup' }, message));
}

function money(amount) {
  var n = Number(amount);
  if (!Number.isFinite(n)) return '';
  if (n >= 1e6) return '$' + (Math.round(n / 1e5) / 10) + 'M';
  if (n >= 1e3) return '$' + Math.round(n / 1e3) + 'k';
  return '$' + Math.round(n);
}

function readAmount(id) {
  var raw = String(document.getElementById(id).value || '').replace(/[$,\s]/g, '').toLowerCase();
  if (!raw) return 0;
  var mult = 1;
  if (/k$/.test(raw)) {
    mult = 1000;
    raw = raw.slice(0, -1);
  } else if (/m$/.test(raw)) {
    mult = 1000000;
    raw = raw.slice(0, -1);
  }
  var n = Number(raw);
  return Number.isFinite(n) && n > 0 ? n * mult : 0;
}

function writeAmount(id, value) {
  var el = document.getElementById(id);
  if (document.activeElement === el) return;
  var n = Number(value);
  el.value = Number.isFinite(n) && n > 0 ? String(n) : '';
}

function presetLabel(value) {
  if (!value) return 'Any';
  if (value >= 1e6) return (value / 1e6) + 'M';
  return (value / 1e3) + 'k';
}

function markPresets() {
  document.querySelectorAll('.presets[data-for]').forEach(function (group) {
    var current = readAmount(group.getAttribute('data-for'));
    group.querySelectorAll('button').forEach(function (button) {
      button.classList.toggle('on', Number(button.getAttribute('data-value')) === current);
    });
  });
}

function readHours() {
  var raw = String(document.getElementById('biasHours').value || '').trim();
  var n = Number(raw);
  if (!raw || !Number.isFinite(n) || n <= 0) return 1;
  return Math.min(48, Math.round(n * 10) / 10);
}

function currentSettings() {
  var next = {
    minUsd: readAmount('minUsd'),
    minFilledUsd: readAmount('minFilledUsd'),
    popupMinUsd: readAmount('popupMinUsd'),
    biasHours: readHours()
  };
  if (walletReady) next.wallet = document.getElementById('wallet').value;
  fields.forEach(function (name) {
    next[name] = document.getElementById(name).checked;
  });
  return next;
}

function saveSoon() {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(function () {
    markPresets();
    ask({ type: 'save', settings: currentSettings() }).then(function (data) {
      renderStatus(data);
    });
  }, 300);
}

function renderFields(settings) {
  settings = settings || {};
  fields.forEach(function (name) {
    var box = document.getElementById(name);
    if (document.activeElement !== box) box.checked = !!settings[name];
  });
  amounts.forEach(function (name) {
    writeAmount(name, settings[name]);
  });
  var wallet = document.getElementById('wallet');
  if (wallet && document.activeElement !== wallet) wallet.value = settings.wallet || '';
  var hours = document.getElementById('biasHours');
  if (hours && document.activeElement !== hours) {
    var span = Number(settings.biasHours);
    hours.value = Number.isFinite(span) && span > 0 ? String(span) : '1';
  }
  walletReady = true;
  markPresets();
  paintPopupMode();
  paintPopup();
  paintPower();
}

function paintPower() {
  var on = document.getElementById('enabled').checked;
  var button = document.getElementById('power');
  button.classList.toggle('off', !on);
  button.textContent = on ? 'Turn the extension off' : 'Extension is off. Click to turn it on.';
  var popupButton = document.getElementById('popup-only');
  popupButton.disabled = !on;
}

function paintPopup() {
  var on = document.getElementById('millionPopup').checked;
  var button = document.getElementById('popup-power');
  button.classList.toggle('off', !on);
  button.textContent = on ? 'Turn the fill popup off' : 'Fill popup is off. Click to turn it on.';
}

function paintPopupMode() {
  var on = document.getElementById('popupOnly').checked;
  var button = document.getElementById('popup-only');
  button.classList.toggle('on', on);
  button.textContent = on
    ? 'Popup only is on. Click to turn the other features back on.'
    : 'Only announce in the fill popup';
}

function pageLine(page) {
  if (!page.lastReadingAt) return page.symbol + ' · refresh that tab once';
  if (!page.primed) {
    var left = Math.max(0, Math.ceil((15000 - (Date.now() - (page.startedAt || Date.now()))) / 1000));
    return page.symbol + ' · learning · ' + left + 's';
  }
  if (!page.orderCount) return page.symbol + ' · no orders read yet';
  var ago = Math.max(0, Math.round((Date.now() - page.lastReadingAt) / 1000));
  return page.symbol + ' · listening · ' + page.orderCount + ' orders · ' + ago + 's ago';
}

function renderStatus(data) {
  if (!data) return;
  var status = data.status || {};
  var pages = status.pages || [];
  var line = 'No pair is open. Use XAU, XAG, or BTC above.';
  if (pages.length) line = pages.map(pageLine).join('\n');
  if (status.voiceName) line += '\nVoice: ' + status.voiceName;
  if (status.lastNote) line += '\n' + status.lastNote;
  document.getElementById('status').textContent = line;
  var list = document.getElementById('recent');
  list.replaceChildren();
  (status.recent || []).forEach(function (item) {
    var li = document.createElement('li');
    var when = new Date(item.at).toLocaleTimeString();
    var kind = item.kind === 'cancelled' ? 'Cancelled'
      : item.kind === 'partial' ? 'Partial'
      : item.kind === 'test' ? 'Test'
      : item.kind === 'summary' ? 'More'
      : 'Filled';
    var title = document.createElement('b');
    title.textContent = kind;
    li.appendChild(title);
    var rest = item.kind === 'test'
      ? ' Voice check · ' + when
      : ' ' + (item.symbol || '') + ' ' + (item.side || '') + ' ' +
        money(item.filledUsd) + ' · ' + when;
    li.appendChild(document.createTextNode(rest));
    list.appendChild(li);
  });
}

['XAU', 'XAG', 'BTC'].forEach(function (symbol) {
  var button = document.createElement('button');
  button.type = 'button';
  button.textContent = symbol;
  button.addEventListener('click', function () {
    ask({ type: 'open', symbol: symbol });
  });
  document.getElementById('pairs').appendChild(button);
});

document.querySelectorAll('.presets[data-for]').forEach(function (group) {
  var target = group.getAttribute('data-for');
  presets.forEach(function (value) {
    var button = document.createElement('button');
    button.type = 'button';
    button.textContent = presetLabel(value);
    button.setAttribute('data-value', String(value));
    button.addEventListener('click', function () {
      document.getElementById(target).value = value ? String(value) : '';
      markPresets();
      ask({ type: 'save', settings: currentSettings() }).then(function (data) {
        renderStatus(data);
      });
    });
    group.appendChild(button);
  });
});

document.getElementById('power').addEventListener('click', function () {
  var box = document.getElementById('enabled');
  box.checked = !box.checked;
  paintPower();
  ask({ type: 'save', settings: currentSettings() }).then(function (data) {
    renderStatus(data);
  });
});

document.getElementById('popup-power').addEventListener('click', function () {
  var box = document.getElementById('millionPopup');
  box.checked = !box.checked;
  paintPopup();
  ask({ type: 'save', settings: currentSettings() }).then(function (data) {
    renderStatus(data);
  });
});

document.getElementById('popup-only').addEventListener('click', function () {
  var box = document.getElementById('popupOnly');
  box.checked = !box.checked;
  paintPopupMode();
  ask({ type: 'save', settings: currentSettings() }).then(function (data) {
    renderStatus(data);
  });
});

fields.forEach(function (name) {
  document.getElementById(name).addEventListener('change', saveSoon);
});
amounts.forEach(function (name) {
  var input = document.getElementById(name);
  input.addEventListener('input', saveSoon);
  input.addEventListener('change', saveSoon);
});
document.getElementById('biasHours').addEventListener('input', saveSoon);
document.getElementById('biasHours').addEventListener('change', saveSoon);
[1, 2, 4, 12, 24].forEach(function (value) {
  var button = document.createElement('button');
  button.type = 'button';
  button.textContent = value + 'h';
  button.addEventListener('click', function () {
    document.getElementById('biasHours').value = String(value);
    ask({ type: 'save', settings: currentSettings() }).then(function (data) {
      renderStatus(data);
    });
  });
  document.getElementById('hour-presets').appendChild(button);
});

document.getElementById('wallet').addEventListener('input', saveSoon);
document.getElementById('wallet').addEventListener('change', saveSoon);
document.getElementById('log').addEventListener('click', function () {
  ask({ type: 'open-log' });
});
document.getElementById('test').addEventListener('click', function () {
  ask({ type: 'test' }).then(function (data) {
    renderStatus(data);
  });
});
document.getElementById('reset').addEventListener('click', function () {
  ask({ type: 'reset' }).then(function (data) {
    renderStatus(data);
  });
});

ask({ type: 'get' }).then(function (data) {
  renderFields(data && data.settings);
  renderStatus(data);
});
setInterval(function () {
  ask({ type: 'get' }).then(renderStatus);
}, 2000);
