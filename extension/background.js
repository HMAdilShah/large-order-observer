importScripts('announce.js', 'wallet.js');

var DEFAULTS = {
  speech: true,
  notifications: true,
  sound: true,
  announceFilled: true,
  speakFilled: false,
  announceCancelled: false,
  announcePartial: false,
  minUsd: 0,
  minFilledUsd: 0,
  volume: 1,
  voiceName: '',
  wallet: '0xecb63caa47c7c4e77f60f1ce858cf28dc2b82b00',
  millionPopup: true,
  popupMinUsd: 0,
  popupOnly: false,
  enabled: true,
  biasHours: 1
};

var PAGE_PATTERNS = [
  'https://www.coinglass.com/large-orderbook-statistics/*',
  'https://www.coinglass.com/*/large-orderbook-statistics/*',
  'https://coinglass.com/large-orderbook-statistics/*',
  'https://coinglass.com/*/large-orderbook-statistics/*'
];

var settings = Object.assign({}, DEFAULTS);
var books = {};
var activity = { recent: [], counts: { filled: 0, cancelled: 0, partial: 0 }, lastNote: '' };
var desks = new Set();
var tabs = {};
var ready = null;
var speaking = Promise.resolve();
var walletState = LargeOrderWallet.emptyState();
var millionNoted = {};
var notedWindowId = null;
var walletFlight = null;
var walletNextAt = 0;

function whenReady() {
  if (!ready) {
    ready = new Promise(function (resolve) {
      chrome.storage.local.get(['settings', 'books', 'activity', 'wallet', 'millionNoted'], function (data) {
        settings = Object.assign({}, DEFAULTS, data.settings || {});
        settings.wallet = LargeOrderWallet.cleanAddress(settings.wallet);
        activity = data.activity || { recent: [], counts: { filled: 0, cancelled: 0, partial: 0 }, lastNote: '' };
        if (!activity.counts) activity.counts = { filled: 0, cancelled: 0, partial: 0 };
        if (!activity.recent) activity.recent = [];
        if (!activity.transcript) activity.transcript = [];
        if (!activity.transcript.length && activity.recent.length) {
          activity.transcript = activity.recent.slice().reverse().map(function (entry) {
            return {
              at: entry.at,
              kind: entry.kind,
              symbol: entry.symbol || '',
              text: entry.text || ''
            };
          });
        }
        Object.keys(data.books || {}).forEach(function (symbol) {
          var saved = data.books[symbol] || {};
          var book = bookFor(symbol);
          book.href = saved.href || '';
          book.lastReadingAt = saved.lastReadingAt || 0;
          book.orderCount = saved.orderCount || 0;
          book.lastNote = saved.lastNote || '';
          book.primed = !!saved.primed;
          book.startedAt = saved.startedAt || 0;
          book.firstSnapshotAt = saved.firstSnapshotAt || 0;
          if (saved.marketPrice > 0) book.marketPrice = saved.marketPrice;
          if (saved.direction) book.direction = saved.direction;
          if (saved.frames) book.frames = saved.frames;
          (saved.seen || []).forEach(function (mark) {
            book.announced[mark] = 1;
            var cut = String(mark).lastIndexOf('|');
            if (cut > 0) {
              var key = String(mark).slice(0, cut);
              var kind = String(mark).slice(cut + 1);
              if (!book.known[key]) book.known[key] = { status: kind, filledUsd: 0, initialUsd: 0 };
            }
          });
          (saved.spoken || []).forEach(function (key) {
            book.spoken[key] = 1;
            if (!book.known[key]) book.known[key] = { status: 'filled', filledUsd: 0, initialUsd: 0 };
          });
        });
        seedSpokenFromLog();
        if (data.millionNoted && typeof data.millionNoted === 'object') millionNoted = data.millionNoted;
        walletState = inflateWallet(data.wallet);
        chrome.storage.local.remove(['state']);
        resolve();
      });
    });
  }
  return ready;
}

function persistSettings() {
  chrome.storage.local.set({ settings: settings });
}

function persistState() {
  chrome.storage.local.set({ books: slimBooks(), activity: activity });
}

function persist() {
  persistSettings();
  persistState();
}

function cleanHours(value) {
  var n = Number(value);
  if (!Number.isFinite(n) || n <= 0) return 1;
  return Math.min(48, Math.round(n * 10) / 10);
}

function cleanAmount(value) {
  var n = Number(String(value).replace(/[$,\s]/g, ''));
  if (!Number.isFinite(n) || n < 0) return 0;
  return n;
}

function symbolFromHref(href) {
  var text = String(href || '');
  var match = text.match(/large-orderbook-statistics\/([A-Za-z0-9]{2,20})/i);
  if (match) return match[1].toUpperCase();
  var query = text.match(/[?&#](?:symbol|coin|pair)=([A-Za-z0-9]{2,20})/i);
  if (query) return query[1].toUpperCase();
  return '';
}

function slimBook(book) {
  var seen = Object.keys(book.announced || {});
  if (seen.length > 2000) seen = seen.slice(seen.length - 2000);
  var spoken = Object.keys(book.spoken || {});
  if (spoken.length > 2000) spoken = spoken.slice(spoken.length - 2000);
  return {
    symbol: book.symbol || '',
    href: book.href || '',
    primed: !!book.primed,
    startedAt: book.startedAt || 0,
    firstSnapshotAt: book.firstSnapshotAt || 0,
    lastReadingAt: book.lastReadingAt || 0,
    orderCount: book.orderCount || 0,
    lastNote: book.lastNote || '',
    seen: seen,
    spoken: spoken,
    marketPrice: book.marketPrice || 0,
    direction: book.direction || '',
    frames: book.frames || {}
  };
}

function slimBooks() {
  var saved = {};
  Object.keys(books).forEach(function (symbol) {
    saved[symbol] = slimBook(books[symbol]);
  });
  return saved;
}

function bookFor(symbol) {
  if (!books[symbol]) {
    books[symbol] = LargeOrderAnnounce.emptyState();
    books[symbol].symbol = symbol;
  }
  if (!books[symbol].known) books[symbol].known = {};
  if (!books[symbol].announced) books[symbol].announced = {};
  if (!books[symbol].spoken) books[symbol].spoken = {};
  return books[symbol];
}

function rememberLogged(entry) {
  if (!entry || entry.kind === 'test' || entry.kind === 'summary') return;
  var symbol = String(entry.symbol || '').toUpperCase();
  var key = LargeOrderAnnounce.wallKey(Object.assign({}, entry, { symbol: symbol }));
  if (!key) return;
  symbol = key.split('|')[0];
  var book = bookFor(symbol);
  book.spoken[key] = entry.at || 1;
  book.known[key] = {
    status: entry.kind || 'filled',
    filledUsd: Number(entry.filledUsd) || 0,
    initialUsd: Number(entry.initialUsd) || 0,
    endMs: Number(entry.at) || null,
    price: entry.price,
    side: entry.side || key.split('|')[1],
    exchange: entry.exchange || '',
    symbol: symbol
  };
  var event = LargeOrderAnnounce.eventKey(Object.assign({}, entry, { symbol: symbol, endMs: entry.at }));
  if (event) book.spoken[event] = entry.at || 1;
  book.announced[key + '|' + (entry.kind || 'filled')] = entry.at || 1;
}

function seedSpokenFromLog() {
  (activity.transcript || []).forEach(rememberLogged);
}

function applyEndedTime(entry, order, endMs) {
  var event = LargeOrderAnnounce.eventKey(order);
  var entryEvent = LargeOrderAnnounce.eventKey(entry);
  if (event && entryEvent === event) {
    entry.at = endMs;
    return;
  }
  var identity = LargeOrderAnnounce.orderIdentity(order);
  if (!identity || LargeOrderAnnounce.orderIdentity(entry) !== identity) return;
  var when = entryEvent ? entryEvent.split('|').pop() : '';
  if (!when) entry.at = endMs;
}

function stampEndedTimes(orders) {
  (orders || []).forEach(function (order) {
    var endMs = Number(order.endMs);
    if (!(endMs > 0)) return;
    (activity.transcript || []).forEach(function (entry) { applyEndedTime(entry, order, endMs); });
    (activity.recent || []).forEach(function (entry) { applyEndedTime(entry, order, endMs); });
  });
}

function noteTab(id, href) {
  if (id == null) return;
  var symbol = symbolFromHref(href);
  tabs[id] = { href: href || '', symbol: symbol };
}

function pageList() {
  var seen = {};
  var pages = [];
  Object.keys(tabs).forEach(function (id) {
    var tab = tabs[id];
    if (!tab.symbol || seen[tab.symbol]) return;
    seen[tab.symbol] = true;
    var book = books[tab.symbol] || {};
    pages.push({
      symbol: tab.symbol,
      href: tab.href,
      primed: !!book.primed,
      startedAt: book.startedAt || 0,
      lastReadingAt: book.lastReadingAt || 0,
      orderCount: book.orderCount || 0,
      lastNote: book.lastNote || ''
    });
  });
  pages.sort(function (a, b) { return a.symbol < b.symbol ? -1 : 1; });
  return pages;
}

function allowedPage(url) {
  return typeof url === 'string' &&
    /^https:\/\/(?:www\.)?coinglass\.com\/large-orderbook-statistics\/[A-Za-z0-9]{2,20}\/?$/.test(url);
}

function priceMap() {
  var prices = {};
  Object.keys(books).forEach(function (symbol) {
    if (books[symbol].marketPrice > 0) prices[symbol] = books[symbol].marketPrice;
  });
  return prices;
}

function rememberPrice(symbol, displayed, rows) {
  if (!/^[A-Z0-9]{2,20}$/.test(symbol || '')) return;
  var book = bookFor(symbol);
  var direct = Number(displayed);
  if (direct > 0) {
    book.marketPrice = direct;
    return;
  }
  var quote = LargeOrderAnnounce.marketPrice(rows || []);
  if (quote > 0) book.marketPrice = quote;
}

function snapshot() {
  var pages = pageList();
  var newest = 0;
  pages.forEach(function (page) {
    if (page.lastReadingAt > newest) newest = page.lastReadingAt;
  });
  return {
    settings: settings,
    status: {
      watching: pages.some(function (page) { return page.lastReadingAt > 0; }),
      lastReadingAt: newest,
      voiceName: settings.voiceName || '',
      lastNote: activity.lastNote || '',
      counts: activity.counts,
      recent: activity.recent || [],
      transcript: activity.transcript || [],
      pages: pages,
      prices: priceMap()
    },
    wallet: (function () {
      var view = LargeOrderWallet.view(walletState, Date.now());
      if (!view.address) view.address = LargeOrderWallet.cleanAddress(settings.wallet);
      return view;
    })()
  };
}

function inflateWallet(saved) {
  var state = LargeOrderWallet.emptyState();
  if (!saved) return state;
  var oids = {};
  (saved.oids || []).forEach(function (id) { oids[String(id)] = 1; });
  state.address = saved.address || '';
  state.primed = !!saved.primed;
  state.oids = oids;
  state.trend = saved.trend || [];
  state.book = saved.book || null;
  state.hold = saved.hold || null;
  state.positions = saved.positions || [];
  state.at = saved.at || 0;
  state.error = saved.error || '';
  return state;
}

function slimWallet(state) {
  var oids = Object.keys((state && state.oids) || {});
  if (oids.length > 4000) oids = oids.slice(oids.length - 4000);
  return {
    address: state.address || '',
    primed: !!state.primed,
    oids: oids,
    trend: state.trend || [],
    book: state.book || null,
    hold: state.hold || null,
    positions: state.positions || [],
    at: state.at || 0,
    error: state.error || ''
  };
}

function persistWallet() {
  chrome.storage.local.set({ wallet: slimWallet(walletState) });
}

var walletWait = null;

function hlInfo(payload) {
  var controller = typeof AbortController === 'function' ? new AbortController() : null;
  var timer = controller ? setTimeout(function () { controller.abort(); }, 12000) : null;
  return fetch('https://api.hyperliquid.xyz/info', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
    signal: controller ? controller.signal : undefined
  }).then(function (res) {
    if (timer) clearTimeout(timer);
    if (!res.ok) throw new Error('http');
    return res.json();
  }, function (err) {
    if (timer) clearTimeout(timer);
    throw err;
  });
}

function applyWalletOrders(address, orders, positions) {
  if (!Array.isArray(orders)) throw new Error('orders');
  var prior = walletState.address === address ? walletState : LargeOrderWallet.emptyState();
  prior.address = address;
  var next = LargeOrderWallet.note(prior, orders, positions || null, Date.now());
  next.address = address;
  walletState = next;
  persistWallet();
}

function receiveWallet(payload) {
  var address = LargeOrderWallet.cleanAddress(payload && payload.address);
  if (!address) return;
  if (payload.error || !Array.isArray(payload.orders)) {
    if (walletWait && walletWait.address === address) walletWait.reject(new Error('orders'));
    return;
  }
  try { applyWalletOrders(address, payload.orders, payload.positions || null); } catch (err) {}
  if (walletWait && walletWait.address === address) walletWait.resolve();
}

var WHALE_PATTERNS = [
  'https://www.coinglass.com/hyperliquid/*',
  'https://coinglass.com/hyperliquid/*'
];

function ensureWatchTab(address) {
  return chrome.tabs.query({ url: WHALE_PATTERNS.concat(PAGE_PATTERNS) }).then(function (found) {
    var tabs = found || [];
    var named = address ? tabs.filter(function (tab) {
      return String(tab.url || '').toLowerCase().indexOf(address) !== -1;
    })[0] : null;
    var whale = tabs.filter(function (tab) { return /\/hyperliquid\//.test(tab.url || ''); })[0];
    var tab = named || whale || tabs[0];
    if (tab) return tab.id;
    return new Promise(function (resolve, reject) {
      chrome.tabs.create({
        url: 'https://www.coinglass.com/hyperliquid/' + address,
        active: false
      }, function (tab) {
        if (!tab) { reject(new Error('tab')); return; }
        function done(id, info) {
          if (id !== tab.id || info.status !== 'complete') return;
          chrome.tabs.onUpdated.removeListener(done);
          setTimeout(function () { resolve(tab.id); }, 1200);
        }
        chrome.tabs.onUpdated.addListener(done);
      });
    });
  });
}

function requestFromPage(address) {
  return ensureWatchTab(address).then(function (tabId) {
    return new Promise(function (resolve, reject) {
      var timer = setTimeout(function () {
        if (walletWait && walletWait.address === address) walletWait = null;
        reject(new Error('timeout'));
      }, 15000);
      walletWait = {
        address: address,
        resolve: function () { clearTimeout(timer); walletWait = null; resolve(); },
        reject: function (err) { clearTimeout(timer); walletWait = null; reject(err); }
      };
      chrome.tabs.sendMessage(tabId, {
        source: 'large-order-extension',
        type: 'wallet',
        address: address
      }).catch(function () {
        clearTimeout(timer);
        walletWait = null;
        reject(new Error('tab'));
      });
    });
  });
}

var dockWatch = 'follow';
var hiddenSymbols = {};
var lastActive = false;

function symbolPaused(symbol) {
  if (!hiddenSymbols[symbol]) return false;
  if (lastActive && (symbol === 'XAU' || symbol === 'XAG')) return false;
  return true;
}

function syncColumnPause() {
  chrome.tabs.query({ url: PAGE_PATTERNS }).then(function (found) {
    (found || []).forEach(function (tab) {
      var symbol = symbolFromHref(tab.url);
      chrome.tabs.sendMessage(tab.id, {
        source: 'large-order-extension',
        type: symbolPaused(symbol) ? 'pause' : 'resume'
      }).catch(function () {});
    });
  }).catch(function () {});
}

function pullWallet(force) {
  if (settings.enabled === false) return Promise.resolve(walletState);
  var now = Date.now();
  if (walletFlight) return walletFlight;
  if (!force && now < walletNextAt) return Promise.resolve(walletState);
  walletNextAt = now + 20000;
  walletFlight = readWallet().then(function () {
    walletFlight = null;
    return walletState;
  }, function () {
    walletFlight = null;
    return walletState;
  });
  return walletFlight;
}

var AT_DEXES = ['', 'xyz', 'flx', 'vntl', 'hyna', 'km', 'cash', 'mkts', 'para', 'io', 'abcd'];

function loadBooks(post, address) {
  var failed = 0;
  return Promise.all(AT_DEXES.map(function (dex) {
    var ordersBody = { type: 'frontendOpenOrders', user: address };
    var stateBody = { type: 'clearinghouseState', user: address };
    if (dex) {
      ordersBody.dex = dex;
      stateBody.dex = dex;
    }
    return Promise.all([
      post(ordersBody).catch(function () { return null; }),
      post(stateBody).catch(function () { return null; })
    ]).then(function (pair) {
      if (!Array.isArray(pair[0])) {
        failed += 1;
        return { orders: [], positions: [] };
      }
      return {
        orders: pair[0].map(function (order) {
          if (!order || order.oid == null) return null;
          return {
            oid: (dex ? dex + ':' : '') + order.oid,
            coin: order.coin,
            side: order.side,
            limitPx: order.limitPx,
            sz: order.sz,
            timestamp: order.timestamp
          };
        }).filter(Boolean),
        positions: pair[1] && Array.isArray(pair[1].assetPositions) ? pair[1].assetPositions : []
      };
    });
  })).then(function (sets) {
    if (failed === AT_DEXES.length) throw new Error('orders');
    var orders = [];
    var positions = [];
    sets.forEach(function (set) {
      orders = orders.concat(set.orders);
      positions = positions.concat(set.positions);
    });
    return { orders: orders, positions: positions };
  });
}

function readWallet() {
  return whenReady().then(function () {
    var address = LargeOrderWallet.cleanAddress(settings.wallet);
    if (!address) {
      walletState = LargeOrderWallet.emptyState();
      persistWallet();
      return;
    }
    if (walletState.address !== address) {
      walletState = LargeOrderWallet.emptyState();
      walletState.address = address;
    }
    walletState.address = address;
    return loadBooks(hlInfo, address).then(function (books) {
      applyWalletOrders(address, books.orders, books.positions);
    }).catch(function () {
      return requestFromPage(address).catch(function () {
        walletState.address = address;
        walletState.error = 'Could not read his orders';
        persistWallet();
      });
    });
  });
}

function sameLogged(a, b) {
  if (!a || !b || a.kind === 'test' || b.kind === 'test') return !!(a && b && a.text && a.text === b.text);
  var repeatLeft = LargeOrderAnnounce.repeatKey(a);
  var repeatRight = LargeOrderAnnounce.repeatKey(b);
  if (repeatLeft && repeatRight && repeatLeft === repeatRight) {
    var minuteLeft = Math.floor((Number(a.endMs) > 0 ? Number(a.endMs) : Number(a.at) || 0) / 60000);
    var minuteRight = Math.floor((Number(b.endMs) > 0 ? Number(b.endMs) : Number(b.at) || 0) / 60000);
    if (minuteLeft && minuteRight && minuteLeft === minuteRight) return true;
    var leftUsd = Number(a.filledUsd) || 0;
    var rightUsd = Number(b.filledUsd) || 0;
    var big = Math.max(leftUsd, rightUsd);
    var small = Math.min(leftUsd, rightUsd);
    if (big > 0 && small / big >= 0.8) return true;
  }
  var left = LargeOrderAnnounce.eventKey(a);
  var right = LargeOrderAnnounce.eventKey(b);
  if (left && right && left === right) return true;
  var idLeft = LargeOrderAnnounce.orderIdentity(a);
  var idRight = LargeOrderAnnounce.orderIdentity(b);
  if (idLeft && idRight && idLeft === idRight) {
    var timeLeft = left ? left.split('|').pop() : '';
    var timeRight = right ? right.split('|').pop() : '';
    if (!timeLeft || !timeRight || timeLeft === timeRight) return true;
  }
  return !!(a.text && a.text === b.text);
}

function pushRecent(entry) {
  var prior = (activity.transcript || []).some(function (old) { return sameLogged(old, entry); });
  if (prior) return false;
  activity.recent.unshift(entry);
  if (activity.recent.length > 12) activity.recent.length = 12;
  if (!activity.transcript) activity.transcript = [];
  activity.transcript.push({
    at: entry.at,
    kind: entry.kind,
    symbol: entry.symbol || '',
    side: entry.side || '',
    exchange: entry.exchange || '',
    price: entry.price,
    initialUsd: entry.initialUsd,
    filledUsd: entry.filledUsd,
    text: entry.text || ''
  });
  if (activity.transcript.length > 2000) {
    activity.transcript.splice(0, activity.transcript.length - 2000);
  }
  return true;
}

async function ensureOffscreen() {
  if (!chrome.offscreen) return false;
  var contexts = [];
  if (chrome.runtime.getContexts) {
    contexts = await chrome.runtime.getContexts({ contextTypes: ['OFFSCREEN_DOCUMENT'] });
  }
  if (contexts.length) return true;
  try {
    await chrome.offscreen.createDocument({
      url: 'offscreen.html',
      reasons: ['AUDIO_PLAYBACK'],
      justification: 'Speak order announcements while the Coinglass tab is in the background.'
    });
    return true;
  } catch (err) {
    return false;
  }
}

function chooseVoice() {
  if (settings.voiceName) return Promise.resolve(settings.voiceName);
  return new Promise(function (resolve) {
    var finished = false;
    function finish(name) {
      if (finished) return;
      finished = true;
      if (name) settings.voiceName = name;
      resolve(settings.voiceName || '');
    }
    if (!chrome.tts || !chrome.tts.getVoices) {
      finish('');
      return;
    }
    try {
      chrome.tts.getVoices(function (voices) {
        finish(LargeOrderAnnounce.pickFemaleVoice(voices || []));
      });
    } catch (err) {
      finish('');
    }
    setTimeout(function () { finish(''); }, 1500);
  });
}

var directionMuteUntil = {};
var speechUntil = 0;

function showCaption(text) {
  try {
    chrome.runtime.sendMessage({ source: 'large-order-extension', type: 'caption', text: text || '' });
  } catch (err) {}
}

function speakDirection(symbol, text) {
  var now = Date.now();
  if (now < speechUntil) return false;
  if (directionMuteUntil[symbol] && now < directionMuteUntil[symbol]) return false;
  directionMuteUntil[symbol] = now + 20000;
  speak(text);
  return true;
}

function speak(text) {
  var now = Date.now();
  if (now < speechUntil) return speaking;
  speechUntil = now + 12000;
  var line = String(text || '');
  showCaption(line);
  if (chrome.tts && chrome.tts.stop) {
    try { chrome.tts.stop(); } catch (err) {}
  }
  speaking = speaking.then(async function () {
    await chooseVoice();
    await new Promise(function (resolve) {
      if (!chrome.tts) {
        showCaption('');
        resolve();
        return;
      }
      var finished = false;
      function done() {
        if (finished) return;
        finished = true;
        showCaption('');
        resolve();
      }
      var options = {
        lang: 'en-US',
        gender: 'female',
        rate: 0.92,
        pitch: 1,
        volume: settings.volume,
        enqueue: false,
        onEvent: function (event) {
          if (!event) return;
          if (event.type === 'end' || event.type === 'error' || event.type === 'cancelled') done();
        }
      };
      if (settings.voiceName) options.voiceName = settings.voiceName;
      try {
        chrome.tts.speak(line, options);
      } catch (err) {
        done();
      }
      setTimeout(done, 20000);
    });
  }).catch(function () {});
  return speaking;
}

function playBeep(ms) {
  speaking = speaking.then(async function () {
    var audio = await ensureOffscreen();
    if (!audio) return;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await chrome.runtime.sendMessage({
          target: 'offscreen',
          type: 'beep',
          ms: ms || 200,
          volume: settings.volume
        });
        return;
      } catch (err) {
        await new Promise(function (resolve) { setTimeout(resolve, 200); });
      }
    }
  }).catch(function () {});
}

function pairName(symbol) {
  if (symbol === 'XAU') return 'Gold';
  if (symbol === 'XAG') return 'Silver';
  if (symbol === 'BTC') return 'Bitcoin';
  return symbol || 'Market';
}

function rememberPopupKeys(keys) {
  var now = Date.now();
  var changed = false;
  (keys || []).forEach(function (key) {
    if (!key || millionNoted[key]) return;
    millionNoted[key] = now;
    changed = true;
  });
  if (!changed) return;
  var list = Object.keys(millionNoted);
  if (list.length > 800) {
    list.sort(function (a, b) { return millionNoted[a] - millionNoted[b]; });
    list.forEach(function (key) {
      if (Object.keys(millionNoted).length <= 800) return;
      if (now - millionNoted[key] < 30 * 60 * 1000) return;
      delete millionNoted[key];
    });
  }
  chrome.storage.local.set({ millionNoted: millionNoted });
}

function filledAmounts(book, orders) {
  var prior = {};
  (orders || []).forEach(function (order) {
    if (!order || !order.id || !book.known) return;
    var previous = book.known[String(order.id)];
    if (previous && previous.status === 'filled') prior[String(order.id)] = Number(previous.filledUsd) || 0;
  });
  return prior;
}

function popupWallKey(order) {
  var price = Number(order && order.price) || 0;
  var side = order && (order.side === 'bid' || order.side === 'ask') ? order.side : '';
  var symbol = String((order && order.symbol) || '').toUpperCase();
  if (!symbol || !side || !(price > 0)) return '';
  var pricePart = price >= 100 ? Math.round(price) : Math.floor(price);
  var initial = Number(order.initialUsd) || 0;
  var sizePart = Math.round(initial / 50000) * 50000;
  var endMs = Number(order.endMs) || 0;
  var when = endMs > 0 ? String(Math.floor(endMs / 60000)) : String(order.endedText || '').replace(/\s+/g, '');
  var exchange = String(order.exchange || '').toLowerCase().replace(/\s+/g, '');
  return [symbol, side, exchange, pricePart, sizePart, when].join('|');
}

function popupKeys(order) {
  var keys = [];
  var wall = popupWallKey(order);
  if (wall) keys.push(wall);
  if (order && order.id) keys.push('id:' + String(order.id));
  return keys;
}

function popupSeen(keys) {
  for (var i = 0; i < keys.length; i++) {
    if (keys[i] && millionNoted[keys[i]]) return true;
  }
  return false;
}

function popupFloor() {
  var min = cleanAmount(settings.popupMinUsd);
  return min > 0 ? min : 0;
}

function fillMeetsPopup(usd) {
  if (!(usd > 0)) return false;
  var min = popupFloor();
  return min > 0 ? usd >= min : true;
}

function offerMillionFills(orders, priorFilled, learning, book) {
  if (settings.enabled === false) return;
  if (settings.millionPopup === false) return;
  var now = Date.now();
  var networkLive = book && book.sawNetworkAt && now - book.sawNetworkAt < 3 * 60 * 1000;
  var hits = [];
  var note = [];
  (orders || []).forEach(function (order) {
    if (!order || LargeOrderAnnounce.classify(order) !== 'filled') return;
    var usd = Number(order.filledUsd) || 0;
    if (!fillMeetsPopup(usd)) return;
    var keys = popupKeys(order);
    if (!keys.length || popupSeen(keys)) return;
    if (order.source === 'dom' && networkLive) {
      note = note.concat(keys);
      return;
    }
    var endMs = Number(order.endMs) || 0;
    if (!(endMs > 0)) {
      var earlier = order.id && book && book.known ? book.known[String(order.id)] : null;
      if (!earlier || earlier.status === 'filled') {
        note = note.concat(keys);
        return;
      }
      endMs = now;
    }
    var age = now - endMs;
    var limit = learning ? 60 * 1000 : 3 * 60 * 1000;
    if (age > limit || endMs - now > 2 * 60 * 1000) {
      note = note.concat(keys);
      return;
    }
    var prior = order.id && Object.prototype.hasOwnProperty.call(priorFilled, String(order.id))
      ? priorFilled[String(order.id)]
      : null;
    if (prior != null && fillMeetsPopup(prior)) {
      note = note.concat(keys);
      return;
    }
    note = note.concat(keys);
    hits.push({
      key: keys[0],
      symbol: order.symbol || '',
      side: order.side || '',
      price: Number(order.price) || 0,
      usd: usd,
      at: endMs,
      exchange: order.exchange || ''
    });
  });
  rememberPopupKeys(note);
  if (hits.length) showMillionNotes(hits);
}

function showMillionNotes(items) {
  if (!items || !items.length || !chrome.storage || !chrome.storage.session || !chrome.windows) return;
  chrome.storage.session.get('millionNotes', function (data) {
    var queue = Array.isArray(data && data.millionNotes) ? data.millionNotes : [];
    var seen = {};
    queue.forEach(function (item) {
      if (item && item.key) seen[item.key] = true;
    });
    var added = false;
    items.forEach(function (item) {
      if (!item || (item.key && seen[item.key])) return;
      if (item.key) seen[item.key] = true;
      queue.unshift(item);
      added = true;
    });
    if (!added) return;
    if (queue.length > 8) queue = queue.slice(0, 8);
    chrome.storage.session.set({ millionNotes: queue }, showNotedWindow);
  });
}

function showNotedWindow() {
  function create() {
    chrome.windows.create({
      url: chrome.runtime.getURL('noted.html'),
      type: 'popup',
      width: 420,
      height: 340,
      focused: true
    }, function (win) {
      notedWindowId = win && win.id;
    });
  }
  if (notedWindowId == null) {
    create();
    return;
  }
  chrome.windows.get(notedWindowId, function (win) {
    if (chrome.runtime.lastError || !win) {
      notedWindowId = null;
      create();
      return;
    }
    chrome.windows.update(notedWindowId, { focused: true, drawAttention: true });
  });
}

function closeNotedWindow() {
  if (chrome.storage && chrome.storage.session) chrome.storage.session.set({ millionNotes: [] });
  if (notedWindowId == null) return;
  var id = notedWindowId;
  notedWindowId = null;
  chrome.windows.remove(id, function () {});
}

function ackMillionNote() {
  if (!chrome.storage || !chrome.storage.session) return;
  chrome.storage.session.get('millionNotes', function (data) {
    var queue = Array.isArray(data && data.millionNotes) ? data.millionNotes.slice(1) : [];
    chrome.storage.session.set({ millionNotes: queue }, function () {
      if (queue.length || notedWindowId == null) return;
      var id = notedWindowId;
      notedWindowId = null;
      chrome.windows.remove(id, function () {});
    });
  });
}

function directionWords(direction) {
  if (direction === 'bid' || direction === 'bullish') return 'Buyers';
  if (direction === 'ask' || direction === 'bearish') return 'Sellers';
  if (direction === 'neutral' || direction === 'balanced') return 'Neutral';
  return 'Neutral';
}

function frameMinutes(frame) {
  if (frame === '10m') return '10 minutes';
  if (frame === '15m') return '15 minutes';
  return '5 minutes';
}

function frameMs(frame) {
  if (frame === '10m') return 10 * 60 * 1000;
  if (frame === '15m') return 15 * 60 * 1000;
  return 5 * 60 * 1000;
}

function frameBook(symbol, frame) {
  return LargeOrderAnnounce.windowBook(sameSymbolEntries(symbol), Date.now(), frameMs(frame));
}

function causeFor(symbol, frame, next) {
  var span = frameMinutes(frame);
  if (next === 'neutral') return 'equal buy and sell in ' + span;
  var want = next === 'ask' ? 'ask' : 'bid';
  var now = Date.now();
  var best = 0;
  sameSymbolEntries(symbol).forEach(function (entry) {
    if (!(Number(entry.at) >= now - frameMs(frame))) return;
    if (entry.side !== want) return;
    var filled = Number(entry.filledUsd) || 0;
    if (filled > best) best = filled;
  });
  var side = want === 'ask' ? 'sell' : 'buy';
  if (!(best > 0)) return side + 's in ' + span;
  return LargeOrderAnnounce.shortSize(best) + ' ' + side + ' in ' + span;
}

function changeLine(change) {
  return LargeOrderAnnounce.directionSpeech({
    symbol: change.symbol,
    frame: change.frame,
    next: change.next,
    at: change.at || Date.now(),
    price: change.price,
    bid: change.bid,
    ask: change.ask
  });
}

function notifyDirection(change) {
  if (settings.notifications === false || !chrome.notifications) return;
  chrome.notifications.create('direction-' + change.symbol + '-' + Date.now(), {
    type: 'basic',
    iconUrl: 'icon128.png',
    title: pairName(change.symbol) + ' direction changed',
    message: (change.spoken || changeLine(change)) + ' Click OK.',
    priority: 2,
    requireInteraction: true,
    buttons: [{ title: 'OK' }]
  });
}

function noteLargeOrder(symbol) {
  var book = bookFor(symbol);
  if (!book.frames) book.frames = {};
  if (!book.frames.largeSeen) book.frames.largeSeen = {};
  var primed = !!book.frames.largePrimed;
  var arrived = false;
  var seen = book.frames.largeSeen;
  sameSymbolEntries(symbol).forEach(function (entry) {
    var size = Math.max(Number(entry.initialUsd) || 0, Number(entry.filledUsd) || 0);
    if (size <= 300000) return;
    var id = LargeOrderAnnounce.orderIdentity(entry);
    if (!id || seen[id]) return;
    seen[id] = 1;
    if (primed) arrived = true;
  });
  book.frames.largePrimed = true;
  return primed && arrived;
}

function biasWindowMs() {
  return cleanHours(settings.biasHours) * 60 * 60 * 1000;
}

function largeHourTotals(symbol) {
  var cut = Date.now() - biasWindowMs();
  var bid = 0;
  var ask = 0;
  var keys = [];
  sameSymbolEntries(symbol).forEach(function (entry) {
    var at = Number(entry.at) || 0;
    if (!(at >= cut)) return;
    var usd = Number(entry.filledUsd) || 0;
    if (!(usd > 300000)) return;
    if (entry.side !== 'bid' && entry.side !== 'ask') return;
    if (entry.side === 'bid') bid += usd;
    else ask += usd;
    var key = LargeOrderAnnounce.eventKey(entry) || [entry.symbol || symbol, at, entry.side, usd].join('|');
    if (key) keys.push(key);
  });
  return { bid: bid, ask: ask, keys: keys };
}

function latchedDaySide(symbol) {
  var totals = largeHourTotals(symbol);
  var heavier = totals.bid > totals.ask ? 'bid' : totals.ask > totals.bid ? 'ask' : '';
  var book = bookFor(symbol);
  if (!book.frames) book.frames = {};
  if (!book.frames.biasSeen) book.frames.biasSeen = {};
  var seen = book.frames.biasSeen;
  var fresh = false;
  totals.keys.forEach(function (key) {
    if (!seen[key]) fresh = true;
    seen[key] = 1;
  });
  var seenKeys = Object.keys(seen);
  if (seenKeys.length > 400) seenKeys.slice(0, seenKeys.length - 300).forEach(function (key) { delete seen[key]; });
  var prior = book.frames.biasSide || '';
  var hours = cleanHours(settings.biasHours);
  if (prior !== 'bid' && prior !== 'ask') {
    book.frames.biasSide = heavier;
    book.frames.biasHours = hours;
    book.frames.dayBid = totals.bid;
    book.frames.dayAsk = totals.ask;
    return null;
  }
  if (book.frames.biasHours !== hours) {
    book.frames.biasSide = heavier;
    book.frames.biasHours = hours;
    book.frames.dayBid = totals.bid;
    book.frames.dayAsk = totals.ask;
    return heavier && heavier !== prior ? { next: heavier, bid: totals.bid, ask: totals.ask } : null;
  }
  if (!fresh || !heavier || heavier === prior) return null;
  book.frames.biasSide = heavier;
  book.frames.biasHours = hours;
  book.frames.dayBid = totals.bid;
  book.frames.dayAsk = totals.ask;
  return { next: heavier, bid: totals.bid, ask: totals.ask };
}

function watchDirection(symbol) {
  if (!symbol) return [];
  var flipped = latchedDaySide(symbol);
  if (!flipped) return [];
  var book = bookFor(symbol);
  return [{
    symbol: symbol,
    frame: 'today',
    previous: '',
    next: flipped.next,
    at: Date.now(),
    price: book.marketPrice || 0,
    bid: flipped.bid,
    ask: flipped.ask
  }];
}

function watchDirections(symbol) {
  if (settings.enabled === false || settings.popupOnly) return false;
  var names = [];
  if (symbol) names = [symbol];
  else {
    var symbols = {};
    (activity.transcript || []).forEach(function (entry) {
      if (entry.symbol) symbols[entry.symbol] = true;
    });
    names = Object.keys(symbols);
  }
  var changes = [];
  names.forEach(function (name) {
    if (symbolPaused(name)) return;
    watchDirection(name).forEach(function (change) { changes.push(change); });
  });
  if (!changes.length) return false;
  var spokenChanges = [];
  var seen = {};
  changes.forEach(function (change) {
    if ((change.frame !== '5m' && change.frame !== 'today') || seen[change.symbol]) return;
    seen[change.symbol] = true;
    spokenChanges.push(change);
  });
  if (!spokenChanges.length) return false;
  var spoken = spokenChanges.map(changeLine).join('. ');
  notifyDirection(Object.assign({}, spokenChanges[0], { spoken: spoken }));
  var said = false;
  if (settings.speech !== false || settings.sound !== false) {
    var one = spokenChanges[0];
    if (one && speakDirection(one.symbol, changeLine(one))) said = true;
  }
  if (said && settings.sound !== false) playBeep(700);
  return true;
}

function recordQuietFills(orders) {
  if (!activity.transcript) activity.transcript = [];
  if (activity.fillsRevision !== 3) {
    activity.transcript = activity.transcript.filter(function (entry) {
      return entry && entry.text;
    });
    activity.fillsRevision = 3;
  }
  var before = activity.transcript.length;
  LargeOrderAnnounce.syncFills(activity.transcript, orders, Date.now());
  return activity.transcript.length !== before;
}

function sameSymbolEntries(symbol) {
  return (activity.transcript || []).filter(function (entry) {
    return entry.symbol === symbol;
  });
}

async function announce(alert) {
  if (settings.enabled === false || settings.popupOnly) return;
  var view = alert.order ? LargeOrderAnnounce.opinion({
    now: Date.now(),
    entries: sameSymbolEntries(alert.order.symbol),
    order: alert.kind === 'summary' ? null : alert.order
  }) : null;
  var spoken = alert.kind === 'test'
    ? LargeOrderAnnounce.speechText({ kind: 'filled', order: alert.order })
    : alert.kind === 'summary'
      ? alert.count + ' more orders changed.'
      : LargeOrderAnnounce.speechText(Object.assign({}, alert, { opinion: view, entries: sameSymbolEntries(alert.order.symbol) }));
  var note = alert.kind === 'test'
    ? { title: 'Test announcement', body: spoken }
    : alert.kind === 'summary'
      ? { title: 'More orders', body: spoken }
      : LargeOrderAnnounce.noteText(alert);
  var brief = alert.order ? LargeOrderAnnounce.readyLine(alert.order, Object.assign({}, view, { at: alert.at || Date.now() })) : '';
  var heard = brief || spoken;
  if (alert.kind === 'filled' && settings.announceFilled === false && !settings.speakFilled && !alert.forceSpeech) heard = '';
  var logged = pushRecent({
    at: alert.at,
    kind: alert.kind,
    announced: true,
    symbol: alert.order.symbol,
    side: alert.order.side,
    exchange: alert.order.exchange,
    price: alert.order.price,
    initialUsd: alert.order.initialUsd,
    filledUsd: alert.order.filledUsd,
    text: spoken
  });
  if (logged && activity.counts[alert.kind] != null) activity.counts[alert.kind] += 1;
  if (!logged && alert.kind !== 'filled') return;
  if (settings.notifications && chrome.notifications) {
    chrome.notifications.create('order-' + alert.at + '-' + alert.kind, {
      type: 'basic',
      iconUrl: 'icon128.png',
      title: spoken.indexOf('Hey Adil') === -1 ? note.title : 'Be ready',
      message: spoken.indexOf('Hey Adil') === -1 ? note.body : spoken,
      priority: 2
    });
  }
  if (settings.sound && !settings.speech && heard) playBeep();
  if (settings.speech && heard) speak(heard);
}

async function onOrders(payload, href) {
  if (settings.enabled === false) return;
  var symbol = symbolFromHref(href) || symbolFromHref(payload && payload.href) ||
    String((payload && payload.symbol) || '').toUpperCase();
  if (!/^[A-Z0-9]{2,20}$/.test(symbol)) return;
  var orders = (payload && payload.orders) || [];
  seedSpokenFromLog();
  var book = bookFor(symbol);
  book.href = href;
  book.symbol = symbol;
  orders.forEach(function (order) {
    order.symbol = symbol;
  });
  stampEndedTimes(orders);
  var wasPrimed = !!book.primed;
  var fromDom = orders.length > 0 && orders.every(function (order) { return order && order.source === 'dom'; });
  if (!fromDom) book.sawNetworkAt = Date.now();
  var priorFilled = filledAmounts(book, orders);
  var alerts = LargeOrderAnnounce.ingest(book, orders, settings, Date.now());
  offerMillionFills(orders, priorFilled, !wasPrimed, book);
  if (settings.popupOnly) {
    persist();
    return;
  }
  if (alerts.length > 5) {
    var extra = alerts.length - 4;
    alerts = alerts.slice(0, 4);
    alerts.push({
      kind: 'summary',
      count: extra,
      at: Date.now(),
      order: {
        symbol: symbol,
        side: '',
        exchange: '',
        price: 0,
        initialUsd: 0,
        filledUsd: 0
      }
    });
  }
  if (book.lastNote) activity.lastNote = symbol + ': ' + book.lastNote;
  for (var i = 0; i < alerts.length; i++) await announce(alerts[i]);
  recordQuietFills(orders);
  watchDirections(symbol);
  persist();
}

async function onHeartbeat(payload, href) {
  if (settings.enabled === false || settings.popupOnly) return;
  var pageHref = (payload && payload.href) || href;
  var symbol = symbolFromHref(pageHref) || String((payload && payload.symbol) || '').toUpperCase();
  if (!/^[A-Z0-9]{2,20}$/.test(symbol)) return;
  rememberPrice(symbol, payload && payload.marketPrice, payload && payload.rows);
  var book = bookFor(symbol);
  book.lastReadingAt = Date.now();
  book.href = pageHref;
  book.symbol = symbol;
  watchDirections(symbol);
  persist();
}

async function handleObserver(message, href) {
  await whenReady();
  if (settings.enabled === false) return;
  var type = message && message.type;
  var payload = (message && message.payload) || {};
  var pageHref = payload.href || href || '';
  if (type === 'wallet') {
    receiveWallet(message);
    return;
  }
  if (type === 'orders') {
    await onOrders(payload, pageHref);
    return;
  }
  if (type === 'dom') {
    var symbol = symbolFromHref(pageHref) || String(payload.symbol || '').toUpperCase();
    rememberPrice(symbol, payload.marketPrice, payload.rows);
    var domOrders = LargeOrderAnnounce.domOrders(payload.rows || [], symbol);
    if (domOrders.length) await onOrders({ orders: domOrders, symbol: symbol }, pageHref);
    else await onHeartbeat(payload, pageHref);
    return;
  }
  if (type === 'heartbeat' || type === 'ready') {
    await onHeartbeat(payload, pageHref);
  }
}

chrome.runtime.onConnect.addListener(function (port) {
  if (port.name === 'watch') {
    var watched = port.sender && port.sender.tab;
    if (watched && watched.id != null) {
      noteTab(watched.id, watched.url);
      port.onDisconnect.addListener(function () { delete tabs[watched.id]; });
    }
    return;
  }
  if (port.name !== 'desk') return;
  desks.add(port);
  port.onDisconnect.addListener(function () { desks.delete(port); });
  port.onMessage.addListener(function (msg) {
    if (!msg || msg.source !== 'large-order-desk') return;
    var ids = Object.keys(tabs);
    if (!ids.length) return;
    if (msg.type === 'reload') ids.forEach(function (id) { chrome.tabs.reload(Number(id)); });
    if (msg.type === 'navigate' && allowedPage(msg.url)) {
      chrome.tabs.update(Number(ids[0]), { url: msg.url });
    }
    if (msg.type === 'rescan') {
      ids.forEach(function (id) {
        chrome.tabs.sendMessage(Number(id), {
          source: 'large-order-extension',
          type: 'rescan',
          ms: msg.ms
        });
      });
    }
  });
});

chrome.runtime.onMessage.addListener(function (msg, sender, sendResponse) {
  if (!msg) return;
  if (msg.target === 'offscreen') return;
  if (msg.source === 'large-order-noted' && msg.type === 'ack') {
    ackMillionNote();
    sendResponse({ ok: true });
    return true;
  }
  if (msg.source === 'large-order-popup') {
    whenReady().then(async function () {
      await chooseVoice();
      if (msg.type === 'save' && msg.settings) {
        var voiceName = settings.voiceName;
        var previousWallet = LargeOrderWallet.cleanAddress(settings.wallet);
        settings = Object.assign({}, DEFAULTS, msg.settings);
        settings.voiceName = voiceName;
        settings.minUsd = cleanAmount(settings.minUsd);
        settings.minFilledUsd = cleanAmount(settings.minFilledUsd);
        settings.popupMinUsd = cleanAmount(settings.popupMinUsd);
        settings.biasHours = cleanHours(settings.biasHours);
        if (!Object.prototype.hasOwnProperty.call(msg.settings, 'wallet')) {
          settings.wallet = previousWallet;
        } else {
          var typedWallet = String(msg.settings.wallet || '').trim();
          var cleanedWallet = LargeOrderWallet.cleanAddress(typedWallet);
          if (!typedWallet) settings.wallet = '';
          else if (cleanedWallet) settings.wallet = cleanedWallet;
          else settings.wallet = previousWallet;
        }
        persistSettings();
        if (settings.millionPopup === false) closeNotedWindow();
        tickOpenPages();
        if (!settings.popupOnly && settings.wallet !== previousWallet) {
          walletState = LargeOrderWallet.emptyState();
          walletState.address = settings.wallet;
          persistWallet();
          pullWallet(true);
        }
      }
      if (msg.type === 'set-wallet') {
        var typedAccount = String(msg.wallet || '').trim();
        var cleanedAccount = LargeOrderWallet.cleanAddress(typedAccount);
        if (!typedAccount) {
          settings.wallet = '';
          walletState = LargeOrderWallet.emptyState();
          persistWallet();
        } else if (!cleanedAccount) {
          walletState.error = 'Paste a full 0x address';
        } else {
          settings.wallet = cleanedAccount;
          if (walletState.address !== cleanedAccount) {
            walletState = LargeOrderWallet.emptyState();
            walletState.address = cleanedAccount;
          }
          persistWallet();
          await pullWallet(true);
        }
        persistSettings();
        sendResponse(snapshot());
        return;
      }
      if (msg.type === 'reset') {
        books = {};
        activity.lastNote = '';
        persist();
      }
      if (msg.type === 'open-log') openLog();
      if (msg.type === 'clear-log') {
        activity.transcript = [];
        persistState();
      }
      if (msg.type === 'columns') {
        hiddenSymbols = {};
        (msg.hidden || []).forEach(function (symbol) {
          if (symbol === 'XAU' || symbol === 'XAG' || symbol === 'BTC') hiddenSymbols[symbol] = true;
        });
        lastActive = !!msg.last;
        dockWatch = msg.book ? 'book' : 'follow';
        if (dockWatch === 'book') {
          try { await pullWallet(true); } catch (err) {}
        }
        syncColumnPause();
        sendResponse(snapshot());
        return;
      }
      if (msg.type === 'dock-mode') {
        dockWatch = msg.mode === 'book' ? 'book' : 'follow';
        if (dockWatch === 'book') {
          try { await pullWallet(true); } catch (err) {}
        }
        sendResponse(snapshot());
        return;
      }
      if (msg.type === 'fetch-symbols') {
        if (settings.enabled === false) {
          sendResponse(snapshot());
          return;
        }
        var symbols = Array.isArray(msg.symbols) ? msg.symbols.filter(function (symbol) {
          return symbol === 'XAU' || symbol === 'XAG';
        }) : [];
        try { await fetchSymbols(symbols); } catch (err) {}
        sendResponse(snapshot());
        return;
      }
      if (msg.type === 'fetch-latest') {
        if (settings.enabled === false) {
          sendResponse(snapshot());
          return;
        }
        var fetchResult = { opened: [], fetched: [], reloaded: [] };
        try { fetchResult = await fetchLatest(); } catch (err) {}
        try { await pullWallet(true); } catch (err) {}
        sendResponse(Object.assign(snapshot(), { fetch: fetchResult }));
        return;
      }
      if (msg.type === 'open' && /^[A-Z0-9]{2,20}$/.test(msg.symbol || '')) {
        chrome.tabs.create({
          url: 'https://www.coinglass.com/large-orderbook-statistics/' + msg.symbol
        });
      }
      if (msg.type === 'test') {
        var sample = pageList()[0];
        await announce({
          at: Date.now(),
          kind: 'test',
          order: {
            symbol: (sample && sample.symbol) || 'XAU',
            exchange: 'Binance',
            market: 'Perpetual',
            side: 'bid',
            price: 4100,
            initialUsd: 1000000,
            filledUsd: 1000000
          }
        });
        persist();
      }
      var shot = snapshot();
      if (msg.type === 'clear-log') shot.cleared = true;
      sendResponse(shot);
    });
    return true;
  }
  if (msg.source !== 'large-order-extension' || msg.type !== 'observer') return;
  var senderHref = '';
  if (sender.tab && sender.tab.id != null) {
    senderHref = sender.tab.url || '';
    noteTab(sender.tab.id, (msg.message && msg.message.payload && msg.message.payload.href) || senderHref);
  }
  desks.forEach(function (port) {
    try {
      port.postMessage({
        source: 'large-order-extension',
        type: 'observer',
        message: msg.message
      });
    } catch (err) {}
  });
  handleObserver(msg.message, senderHref).then(function () { sendResponse({ ok: true }); });
  return true;
});

function openLog() {
  var url = chrome.runtime.getURL('log.html');
  chrome.tabs.query({ url: url }, function (found) {
    if (found && found[0]) {
      chrome.tabs.update(found[0].id, { active: true });
      if (found[0].windowId != null && chrome.windows) {
        chrome.windows.update(found[0].windowId, { focused: true });
      }
      return;
    }
    chrome.tabs.create({ url: url });
  });
}

function pingPage(tabId) {
  return chrome.tabs.sendMessage(tabId, {
    source: 'large-order-extension',
    type: 'rescan'
  }).then(function () { return true; }).catch(function () { return false; });
}

function fetchSymbols(symbols) {
  if (!symbols.length) return Promise.resolve();
  return chrome.tabs.query({ url: PAGE_PATTERNS }).then(function (found) {
    var have = {};
    var jobs = [];
    (found || []).forEach(function (tab) {
      var symbol = symbolFromHref(tab.url);
      if (symbols.indexOf(symbol) < 0) return;
      have[symbol] = true;
      jobs.push(pingPage(tab.id).then(function (ok) {
        if (!ok) chrome.tabs.reload(tab.id);
      }));
    });
    symbols.forEach(function (symbol) {
      if (have[symbol]) return;
      chrome.tabs.create({
        url: 'https://www.coinglass.com/large-orderbook-statistics/' + symbol,
        active: false
      });
    });
    return Promise.all(jobs);
  });
}

function fetchLatest() {
  return chrome.tabs.query({ url: PAGE_PATTERNS }).then(function (found) {
    if (!found || !found.length) {
      ['XAU', 'XAG', 'BTC'].forEach(function (symbol) {
        chrome.tabs.create({
          url: 'https://www.coinglass.com/large-orderbook-statistics/' + symbol,
          active: false
        });
      });
      return { opened: ['XAU', 'XAG', 'BTC'], fetched: [], reloaded: [] };
    }
    return Promise.all(found.map(function (tab) {
      var symbol = symbolFromHref(tab.url) || 'tab';
      return pingPage(tab.id).then(function (ok) {
        if (ok) return { fetched: symbol };
        chrome.tabs.reload(tab.id);
        return { reloaded: symbol };
      });
    })).then(function (results) {
      return {
        opened: [],
        fetched: results.map(function (item) { return item.fetched; }).filter(Boolean),
        reloaded: results.map(function (item) { return item.reloaded; }).filter(Boolean)
      };
    });
  });
}

function tickOpenPages() {
  chrome.tabs.query({ url: PAGE_PATTERNS }).then(function (found) {
    if (!found || !found.length) return;
    var live = {};
    found.forEach(function (tab) {
      var previous = tabs[tab.id] || {};
      live[tab.id] = {
        href: tab.url || previous.href || '',
        symbol: symbolFromHref(tab.url) || previous.symbol || ''
      };
      if (settings.enabled === false) {
        chrome.tabs.sendMessage(tab.id, {
          source: 'large-order-extension',
          type: 'off'
        }).catch(function () {});
      } else if (!settings.popupOnly && (live[tab.id].symbol === 'XAU' || live[tab.id].symbol === 'XAG' || !symbolPaused(live[tab.id].symbol))) {
        chrome.tabs.sendMessage(tab.id, {
          source: 'large-order-extension',
          type: 'tick'
        }).catch(function () {});
      } else if (settings.popupOnly) {
        chrome.tabs.sendMessage(tab.id, {
          source: 'large-order-extension',
          type: 'quiet'
        }).catch(function () {});
      } else {
        chrome.tabs.sendMessage(tab.id, {
          source: 'large-order-extension',
          type: 'pause'
        }).catch(function () {});
      }
    });
    Object.keys(tabs).forEach(function (id) {
      if (!live[id]) live[id] = tabs[id];
    });
    tabs = live;
  }).catch(function () {});
}

if (chrome.notifications) {
  chrome.notifications.onButtonClicked.addListener(function (id) {
    chrome.notifications.clear(id);
  });
  chrome.notifications.onClicked.addListener(function (id) {
    chrome.notifications.clear(id);
  });
}

if (chrome.windows && chrome.windows.onRemoved) {
  chrome.windows.onRemoved.addListener(function (id) {
    if (id === notedWindowId) notedWindowId = null;
  });
}

chrome.alarms.create('scan', { periodInMinutes: 0.5 });
chrome.alarms.onAlarm.addListener(function (alarm) {
  if (alarm.name !== 'scan') return;
  tickOpenPages();
  whenReady().then(function () {
    if (settings.enabled === false || settings.popupOnly) return;
    if (watchDirections()) persist();
    if (dockWatch === 'book') pullWallet();
  });
});
whenReady().then(tickOpenPages);
