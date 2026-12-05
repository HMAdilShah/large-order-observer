var PAIRS = [
  { symbol: 'XAU', name: 'Gold' },
  { symbol: 'XAG', name: 'Silver' },
  { symbol: 'BTC', name: 'Bitcoin' }
];
var WINDOWS = [
  { label: '5m', ms: 5 * 60 * 1000, band: 'now' },
  { label: '10m', ms: 10 * 60 * 1000, band: 'minutes' },
  { label: '15m', ms: 15 * 60 * 1000, band: 'minutes' },
  { label: '30m', ms: 30 * 60 * 1000, band: 'minutes' },
  { label: '1h', ms: 60 * 60 * 1000, band: 'hours' },
  { label: '2h', ms: 2 * 60 * 60 * 1000, band: 'hours' },
  { label: '4h', ms: 4 * 60 * 60 * 1000, band: 'hours' },
  { label: '12h', ms: 12 * 60 * 60 * 1000, band: 'longer' },
  { label: '24h', ms: 24 * 60 * 60 * 1000, band: 'longer' }
];

function trimNumber(n) {
  var text = (Math.round(n * 100) / 100).toFixed(2);
  return text.replace(/\.00$/, '').replace(/(\.\d)0$/, '$1');
}

function money(amount) {
  var n = Number(amount);
  if (!Number.isFinite(n) || n <= 0) return '$0';
  if (n >= 1e9) return '$' + trimNumber(n / 1e9) + 'B';
  if (n >= 1e6) return '$' + trimNumber(n / 1e6) + 'M';
  if (n >= 1e5) return '$' + trimNumber(n / 1e3) + 'k';
  return '$' + Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ',');
}

function formatPrice(price) {
  var n = Number(price);
  if (!(n > 0)) return '—';
  var digits = n >= 100 ? 1 : 2;
  var text = n.toFixed(digits);
  var parts = text.split('.');
  parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
  return parts.join('.');
}

function entrySide(entry) {
  if (!entry) return '';
  if (entry.side === 'bid' || entry.side === 'ask') return entry.side;
  var text = String(entry.text || '').toLowerCase();
  if (text.indexOf('bid side') !== -1) return 'bid';
  if (text.indexOf('ask side') !== -1) return 'ask';
  return '';
}

function spokenDollars(text, label) {
  var match = String(text || '').toLowerCase().match(new RegExp(label + ' ([0-9.]+) (billion|million|thousand) dollars'));
  if (!match) {
    var plain = String(text || '').toLowerCase().match(new RegExp(label + ' ([0-9.]+) dollars'));
    return plain ? Number(plain[1]) : 0;
  }
  var n = Number(match[1]);
  if (!Number.isFinite(n)) return 0;
  if (match[2] === 'billion') return n * 1e9;
  if (match[2] === 'million') return n * 1e6;
  return n * 1e3;
}

function entryFilled(entry) {
  var n = Number(entry.filledUsd);
  var spoken = spokenDollars(entry.text, 'filled amount');
  if (Number.isFinite(n) && n > 0) return n;
  if (spoken > 0) return spoken;
  if (Number.isFinite(n) && n >= 0 && entry.filledUsd != null && entry.filledUsd !== '') return n;
  return 0;
}

function entryInitial(entry) {
  var n = Number(entry.initialUsd);
  if (Number.isFinite(n) && n > 0) return n;
  return spokenDollars(entry.text, 'initial size');
}

function countsTowardFill(entry) {
  if (!entry || entry.kind === 'test' || entry.kind === 'summary') return false;
  if (!(Number(entry.filledUsd) > 0) && !(spokenDollars(entry.text, 'filled amount') > 0)) return false;
  return !entry.kind || entry.kind === 'filled' || entry.kind === 'partial' || entry.kind === 'cancelled' || entry.kind === 'open';
}

function sumSides(entries) {
  var totals = { bid: 0, ask: 0 };
  entries.forEach(function (entry) {
    if (!countsTowardFill(entry)) return;
    var side = entrySide(entry);
    if (side === 'bid' || side === 'ask') totals[side] += entryFilled(entry);
  });
  return totals;
}

function minuteKey(at) {
  var date = new Date(at);
  return date.getFullYear() + '-' + date.getMonth() + '-' + date.getDate() + '-' +
    date.getHours() + '-' + date.getMinutes();
}

function two(n) {
  return (n < 10 ? '0' : '') + n;
}

function minuteLabel(at) {
  var date = new Date(at);
  return two(date.getMonth() + 1) + '-' + two(date.getDate()) + ' ' +
    two(date.getHours()) + ':' + two(date.getMinutes());
}

function el(tag, className, text) {
  var node = document.createElement(tag);
  if (className) node.className = className;
  if (text != null) node.textContent = text;
  return node;
}

function entryPrice(entry) {
  var n = Number(entry.price);
  if (n > 0) return n;
  var match = String(entry.text || '').match(/price ([0-9]+(?:\.[0-9]+)?)/i);
  return match ? Number(match[1]) : 0;
}

function orderRepeatKey(entry) {
  if (!entry) return '';
  if (typeof LargeOrderAnnounce !== 'undefined' && LargeOrderAnnounce.repeatKey) {
    var key = LargeOrderAnnounce.repeatKey(entry);
    if (key) return key;
  }
  var price = entryPrice(entry);
  var pricePart = price >= 100 ? Math.round(price) : Math.round(price * 10) / 10;
  var initial = entryInitial(entry) || entryFilled(entry);
  return [entry.symbol || '', entrySide(entry), pricePart, Math.round(initial / 50000) * 50000].join('|');
}

function bookGroupKey(entry) {
  if (typeof LargeOrderAnnounce !== 'undefined' && LargeOrderAnnounce.bookKey) {
    var key = LargeOrderAnnounce.bookKey(entry);
    if (key) return key;
  }
  return '';
}

function collapsedOrders(rows) {
  var books = {};
  (rows || []).forEach(function (entry) {
    if (!countsTowardFill(entry)) return;
    var side = entrySide(entry);
    if (side !== 'bid' && side !== 'ask') return;
    var book = bookGroupKey(entry) || orderRepeatKey(entry) || entryMark(entry);
    var found = books[book];
    if (!found) {
      found = { usd: 0, at: 0, entry: entry };
      books[book] = found;
    }
    found.usd += entryFilled(entry);
    if (!(found.at > entry.at)) {
      found.at = entry.at;
      found.entry = entry;
    }
  });
  var walls = {};
  Object.keys(books).forEach(function (book) {
    var row = books[book];
    var wall = orderRepeatKey(row.entry) || book;
    var prior = walls[wall];
    if (!prior || row.usd > prior.usd) {
      walls[wall] = { key: wall, usd: row.usd, at: row.at, entry: row.entry };
    } else if (row.at > prior.at) {
      prior.at = row.at;
    }
  });
  var list = [];
  Object.keys(walls).forEach(function (wall) { list.push(walls[wall]); });
  return list;
}

function millionFill(rows) {
  return collapsedOrders(rows).filter(function (group) {
    return group.usd > 1000000;
  }).sort(function (a, b) { return b.at - a.at; });
}

var signalMemory = {};

function loadSignalMemory() {
  try {
    signalMemory = JSON.parse(sessionStorage.getItem('loo-signal-memory') || '{}') || {};
  } catch (err) {
    signalMemory = {};
  }
}

function saveSignalMemory() {
  try { sessionStorage.setItem('loo-signal-memory', JSON.stringify(signalMemory)); } catch (err) {}
}

function slimSignal(group) {
  return {
    key: group.key,
    usd: group.usd,
    at: group.at,
    side: group.side || entrySide(group.entry),
    price: group.price > 0 ? group.price : entryPrice(group.entry)
  };
}

function sameSignal(a, b) {
  if (!a || !b) return false;
  if (a.key && b.key && a.key === b.key) return true;
  if (!a.side || a.side !== b.side) return false;
  var priceA = Number(a.price) || 0;
  var priceB = Number(b.price) || 0;
  var tol = priceA >= 100 || priceB >= 100 ? 1 : 0.1;
  if (!(priceA > 0) || !(priceB > 0) || Math.abs(priceA - priceB) > tol) return false;
  var big = Math.max(Number(a.usd) || 0, Number(b.usd) || 0);
  var small = Math.min(Number(a.usd) || 0, Number(b.usd) || 0);
  return big > 0 && small / big >= 0.8;
}

function noteSignal(symbol, hits) {
  var latest = hits && hits[0];
  var mem = signalMemory[symbol] || { now: null, last: null };
  if (mem.last && mem.now && sameSignal(mem.last, mem.now)) mem.last = null;
  if (!latest) {
    signalMemory[symbol] = mem;
    return mem;
  }
  var slim = slimSignal(latest);
  if (!mem.now || sameSignal(mem.now, slim)) {
    if (!mem.now || slim.usd >= mem.now.usd) mem.now = slim;
    if (mem.last && sameSignal(mem.last, mem.now)) mem.last = null;
    signalMemory[symbol] = mem;
    saveSignalMemory();
    return mem;
  }
  if (!mem.last || mem.now.usd > mem.last.usd) mem.last = mem.now;
  mem.now = slim;
  if (mem.last && sameSignal(mem.last, mem.now)) mem.last = null;
  signalMemory[symbol] = mem;
  saveSignalMemory();
  return mem;
}

function signalPrice(group) {
  if (group.price > 0) return group.price;
  return group.entry ? entryPrice(group.entry) : 0;
}

function signalSide(group) {
  return group.side || (group.entry ? entrySide(group.entry) : '');
}

function millionLine(group, label) {
  var side = signalSide(group);
  var box = el('div', 'million ' + side);
  box.appendChild(el('b', 'tag', label));
  var price = formatPrice(signalPrice(group));
  box.appendChild(el('span', '', money(group.usd) + ' ' + (side === 'bid' ? 'B' : 'S') + (price !== '—' ? ' ' + price : '') + ' ' + signalClock(group.at)));
  return box;
}

function millionCompare(current, previous) {
  var mark = previous.usd > current.usd ? '>' : current.usd > previous.usd ? '<' : '=';
  return el('div', 'million-compare', money(previous.usd) + ' ' + mark + ' ' + money(current.usd));
}

function workedFigure(group, marketPrice) {
  var fill = Number(signalPrice(group));
  var now = Number(marketPrice);
  if (!(fill > 0) || !(now > 0)) return '';
  var delta = signalSide(group) === 'ask' ? fill - now : now - fill;
  var digits = Math.abs(delta) >= 100 ? 1 : 2;
  var text = Math.abs(delta).toFixed(digits);
  if (delta > 0) return '+' + text;
  if (delta < 0) return '-' + text;
  return '0';
}

function workedBlock(hits, marketPrice) {
  var box = el('div', 'worked');
  hits.slice(0, 5).forEach(function (group) {
    var side = signalSide(group);
    var move = workedFigure(group, marketPrice);
    box.appendChild(el('span', side, money(group.usd) + ' ' + (side === 'bid' ? 'B' : 'S') + ' ' + signalClock(group.at) + (move ? ' ' + move : '')));
  });
  return box;
}

function millionBlock(mem) {
  var box = el('div', 'million-set');
  if (mem.now) box.appendChild(millionLine(mem.now, 'Now'));
  if (mem.last) {
    box.appendChild(millionLine(mem.last, 'Last'));
    box.appendChild(millionCompare(mem.now, mem.last));
  }
  return box;
}

function latestFilled(rows) {
  var best = null;
  rows.forEach(function (entry) {
    if (!countsTowardFill(entry)) return;
    if (!best || entry.at > best.at) best = entry;
  });
  return best;
}

function biggestOrders(rows, count) {
  return collapsedOrders(rows).filter(function (group) {
    return group.usd > 1000000;
  }).sort(function (a, b) {
    return b.at - a.at;
  }).slice(0, count || 5).map(function (group) {
    return Object.assign({}, group.entry, { filledUsd: group.usd, at: group.at });
  });
}

function entryMark(entry) {
  if (!entry) return '';
  if (typeof LargeOrderAnnounce !== 'undefined') {
    var key = LargeOrderAnnounce.eventKey(entry) || LargeOrderAnnounce.wallKey(entry);
    if (key) return key;
  }
  return [entry.at || '', entry.side || '', entry.price || '', entry.filledUsd || ''].join('|');
}

function sideWord(entry) {
  var side = entrySide(entry);
  if (side === 'ask') return 'Sell';
  if (side === 'bid') return 'Buy';
  return '';
}

function sideClass(entry) {
  var side = entrySide(entry);
  return side === 'ask' || side === 'bid' ? side : '';
}

function latestOrder(rows) {
  var best = null;
  rows.forEach(function (entry) {
    if (!best || entry.at > best.at) best = entry;
  });
  return best;
}

function startOfDay(now) {
  var date = new Date(now);
  date.setHours(0, 0, 0, 0);
  return date.getTime();
}

function dayTotals(rows, now) {
  var start = startOfDay(now);
  return sumSides(rows.filter(function (entry) { return entry.at >= start; }));
}

function expectWord(side) {
  if (side === 'bid') return 'Bullish';
  if (side === 'ask') return 'Bearish';
  if (side === 'neutral') return 'Neutral';
  return 'No read';
}

function windowTotals(rows, now, ms) {
  return sumSides(rows.filter(function (entry) { return entry.at >= now - ms; }));
}

function windowParts(rows, now, ms) {
  var full = { bid: 0, ask: 0 };
  var part = { bid: 0, ask: 0 };
  rows.forEach(function (entry) {
    if (!(entry.at >= now - ms) || !countsTowardFill(entry)) return;
    var side = entrySide(entry);
    if (side !== 'bid' && side !== 'ask') return;
    var amount = entryFilled(entry);
    if (!(amount > 0)) return;
    var bucket = entry.kind === 'filled' ? full : part;
    bucket[side] += amount;
  });
  return {
    full: full,
    part: part,
    bid: full.bid + part.bid,
    ask: full.ask + part.ask
  };
}

function windowBig(rows, now, ms) {
  var cut = now - ms;
  var inside = [];
  (rows || []).forEach(function (entry) {
    if (entry && entry.at >= cut) inside.push(entry);
  });
  var bid = 0;
  var ask = 0;
  collapsedOrders(inside).forEach(function (group) {
    var side = entrySide(group.entry);
    if (side === 'bid' && group.usd > bid) bid = group.usd;
    else if (side === 'ask' && group.usd > ask) ask = group.usd;
  });
  return { bid: bid, ask: ask };
}

function shareBar(bid, ask) {
  var bar = el('span', 'hbar');
  var buyUsd = Number(bid) || 0;
  var sellUsd = Number(ask) || 0;
  var total = buyUsd + sellUsd;
  var buy = el('span', 'bid');
  var sell = el('span', 'ask');
  if (total > 0) {
    buy.style.width = (100 * buyUsd / total) + '%';
    sell.style.width = (100 * sellUsd / total) + '%';
  }
  bar.appendChild(buy);
  bar.appendChild(sell);
  return bar;
}

function strengthFrom(rows, now, startIndex) {
  for (var i = startIndex; i < WINDOWS.length; i++) {
    var strength = strengthOf(windowTotals(rows, now, WINDOWS[i].ms));
    if (strength.side) return strength;
  }
  return strengthOf(sumSides(rows));
}

function currentStrength(rows, now) {
  var strength = strengthFrom(rows, now, 0);
  if (!strength.side) return { text: 'No fill yet', cls: '', side: '' };
  return strength;
}

function orderBrief(entry) {
  if (!entry) return '—';
  var kind = entry.kind === 'cancelled' ? 'Cancelled' : entry.kind === 'partial' ? 'Partial' : 'Filled';
  return [minuteLabel(entry.at), kind, sideWord(entry), formatPrice(entryPrice(entry)), money(entryFilled(entry))].filter(Boolean).join(' · ');
}

function whoWord(side) {
  if (side === 'bid') return 'Buyers';
  if (side === 'ask') return 'Sellers';
  if (side === 'neutral') return 'Neutral';
  return '—';
}

function strengthOf(totals) {
  if (!totals.bid && !totals.ask) return { text: 'No fill', cls: '', side: '' };
  if (totals.bid === totals.ask) return { text: 'Neutral', cls: 'neutral', side: 'neutral' };
  if (totals.bid > totals.ask) return { text: 'Buyer stronger', cls: 'long', side: 'bid' };
  return { text: 'Seller stronger', cls: 'short', side: 'ask' };
}

function leadClass(side, strengthSide) {
  return side + (strengthSide && side === strengthSide ? ' lead' : '');
}

function onceEach(entries) {
  var grouped = {};
  var order = [];
  (entries || []).forEach(function (entry) {
    var wall = orderRepeatKey(entry);
    var key = wall || [entry.symbol || '', entry.side || '', entry.price || '', entry.at || '', entry.kind || '', entry.text || ''].join('|');
    if (!grouped[key]) {
      grouped[key] = [];
      order.push(key);
    }
    grouped[key].push(entry);
  });
  var kept = [];
  order.forEach(function (key) {
    var rows = grouped[key].slice().sort(function (a, b) { return (Number(a.at) || 0) - (Number(b.at) || 0); });
    var accepted = [];
    rows.forEach(function (entry) {
      var usd = entryFilled(entry);
      var minute = Math.floor((Number(entry.at) || 0) / 60000);
      var sameMinute = null;
      for (var i = 0; i < accepted.length; i++) {
        if (Math.floor((Number(accepted[i].at) || 0) / 60000) === minute) sameMinute = accepted[i];
      }
      if (sameMinute) {
        if (usd > entryFilled(sameMinute)) accepted[accepted.indexOf(sameMinute)] = entry;
        return;
      }
      var repeat = false;
      for (var j = 0; j < accepted.length; j++) {
        var priorUsd = entryFilled(accepted[j]);
        var big = Math.max(usd, priorUsd);
        var small = Math.min(usd, priorUsd);
        if (big > 0 && small / big >= 0.8) repeat = true;
      }
      if (repeat) return;
      accepted.push(entry);
    });
    accepted.forEach(function (entry) { kept.push(entry); });
  });
  return kept;
}

var heldRows = {};
var todayHold = {};
var biasHours = 1;
var biasSeen = {};
var heldWalletView = null;
var LARGE_USD = 300000;

function saveBias() {
  try {
    sessionStorage.setItem('loo-bias', JSON.stringify({ seen: biasSeen, hold: todayHold, hours: biasHours }));
  } catch (err) {}
}

try {
  var savedBias = JSON.parse(sessionStorage.getItem('loo-bias') || '{}');
  if (savedBias && savedBias.seen) biasSeen = savedBias.seen;
  if (savedBias && savedBias.hold) todayHold = savedBias.hold;
  if (savedBias && Number(savedBias.hours) > 0) biasHours = Number(savedBias.hours);
} catch (err) {}

function setBiasHours(hours) {
  var n = Number(hours);
  if (!Number.isFinite(n) || n <= 0) n = 1;
  biasHours = Math.min(48, Math.round(n * 10) / 10);
}

function biasLabel() {
  return (biasHours % 1 === 0 ? String(biasHours) : String(biasHours)) + 'h';
}

function biasBook(rows, now) {
  var cut = now - biasHours * 60 * 60 * 1000;
  var bid = 0;
  var ask = 0;
  var keys = [];
  (rows || []).forEach(function (entry) {
    if (!((Number(entry.at) || 0) >= cut) || !countsTowardFill(entry)) return;
    var usd = entryFilled(entry);
    if (!(usd > LARGE_USD)) return;
    var side = entrySide(entry);
    if (side === 'bid') bid += usd;
    else if (side === 'ask') ask += usd;
    else return;
    var key = typeof LargeOrderAnnounce !== 'undefined' && LargeOrderAnnounce.eventKey
      ? LargeOrderAnnounce.eventKey(entry)
      : [entry.symbol || '', entry.at || '', side, usd].join('|');
    if (key) keys.push(key);
  });
  return { bid: bid, ask: ask, keys: keys };
}

function noteBiasOrders(symbol, keys) {
  if (!biasSeen[symbol]) biasSeen[symbol] = {};
  var seen = biasSeen[symbol];
  var fresh = false;
  (keys || []).forEach(function (key) {
    if (!seen[key]) fresh = true;
    seen[key] = 1;
  });
  var stored = Object.keys(seen);
  if (stored.length > 400) stored.slice(0, stored.length - 300).forEach(function (key) { delete seen[key]; });
  return fresh;
}

function keepRows(symbol, fresh) {
  if (fresh.length) {
    heldRows[symbol] = fresh;
    return fresh;
  }
  return heldRows[symbol] || [];
}

function dominantReading(readings) {
  var order = ['24h', '12h', '4h', '2h', '1h', '30m', '15m', '10m', '5m'];
  var byLabel = {};
  readings.forEach(function (reading) { byLabel[reading.windowSpan.label] = reading; });
  var fallback = readings[0];
  for (var i = 0; i < order.length; i++) {
    var reading = byLabel[order[i]];
    if (!reading) continue;
    if (!fallback || !fallback.own.side) fallback = reading;
    if (reading.own.side === 'bid' || reading.own.side === 'ask') return reading;
  }
  return fallback;
}

function followWord(side) {
  if (side === 'ask') return 'Follow sell';
  if (side === 'bid') return 'Follow buy';
  return '';
}

function walletFollowSide(wallet) {
  if (!wallet) return '';
  if (wallet.holding === 'bid' || wallet.holding === 'ask') return wallet.holding;
  if (wallet.opening === 'bid' || wallet.opening === 'ask') return wallet.opening;
  return '';
}

var pageWallet = null;
var pageWalletError = '';

function shownWallet(data) {
  var wallet = (data && data.wallet) || {};
  if (!wallet.address && data && data.settings && data.settings.wallet) {
    wallet = Object.assign({}, wallet, { address: data.settings.wallet });
  }
  var book = wallet.book || {};
  var hold = wallet.hold || {};
  var has = (book.buyUsd || 0) + (book.sellUsd || 0) + (hold.longUsd || 0) + (hold.shortUsd || 0) > 0;
  if (wallet.address && heldWalletView && heldWalletView.address !== wallet.address) heldWalletView = null;
  if (wallet.address && has) heldWalletView = wallet;
  if (!has && heldWalletView && (!wallet.address || heldWalletView.address === wallet.address)) wallet = heldWalletView;
  if (pageWallet && pageWallet.address && pageWallet.at && typeof LargeOrderWallet !== 'undefined') {
    var local = LargeOrderWallet.view(pageWallet, Date.now());
    if (!wallet.at || local.at >= wallet.at) return local;
  }
  if (pageWalletError && wallet && !(wallet.at > 0)) {
    wallet = Object.assign({}, wallet, { error: pageWalletError });
  }
  return wallet;
}

function heldTodaySide(symbol, bid, ask, fresh) {
  var heavier = bid > ask ? 'bid' : ask > bid ? 'ask' : '';
  var prior = todayHold[symbol] || {};
  if (prior.side !== 'bid' && prior.side !== 'ask' || prior.hours !== biasHours) {
    todayHold[symbol] = { side: heavier, at: Date.now(), hours: biasHours, previous: prior.side && prior.side !== heavier ? prior.side : '' };
    saveBias();
    return heavier;
  }
  if (!fresh || !heavier || heavier === prior.side) return prior.side;
  todayHold[symbol] = { side: heavier, at: Date.now(), hours: biasHours, previous: prior.side };
  saveBias();
  return heavier;
}
var seenFrames = {};
var directionHints = {};
var priceMarks = {};
var directionLog = {};

function loadMarks() {
  try {
    var saved = JSON.parse(sessionStorage.getItem('loo-frame-marks') || '{}');
    if (saved.seen) seenFrames = saved.seen;
    if (saved.hints) directionHints = saved.hints;
    if (saved.prices) priceMarks = saved.prices;
    if (saved.directions) directionLog = saved.directions;
  } catch (err) {}
}

function saveMarks() {
  try {
    sessionStorage.setItem('loo-frame-marks', JSON.stringify({ seen: seenFrames, hints: directionHints, prices: priceMarks, directions: directionLog }));
  } catch (err) {}
}

loadMarks();

function directionWord(side) {
  if (side === 'bid') return 'bullish';
  if (side === 'ask') return 'bearish';
  if (side === 'neutral') return 'neutral';
  return '';
}

function noteDirection(symbol, side, now) {
  var next = side === 'bid' || side === 'ask' || side === 'neutral' ? side : '';
  var prior = directionLog[symbol];
  if (!prior) {
    directionLog[symbol] = { side: next, at: next ? now : 0, previous: '' };
    saveMarks();
    return directionLog[symbol];
  }
  if (prior.side === next) return prior;
  directionLog[symbol] = { side: next, at: now, previous: prior.side || '' };
  saveMarks();
  return directionLog[symbol];
}

function directionHistory(mark) {
  if (!mark || !mark.side) return 'No direction yet';
  var text = 'Now ' + whoWord(mark.side);
  if (mark.previous) text += ' · was ' + whoWord(mark.previous);
  if (mark.at) text += ' · ' + (mark.previous ? 'changed ' : 'since ') + signalClock(mark.at);
  return text;
}

function signalClock(at) {
  var date = new Date(at);
  return two(date.getHours()) + ':' + two(date.getMinutes());
}

function spanLen(start, end) {
  if (!(start > 0) || !(end > start)) return '0m';
  var mins = Math.floor((end - start) / 60000);
  if (mins < 1) return '<1m';
  if (mins < 60) return mins + 'm';
  var hours = Math.floor(mins / 60);
  var rem = mins % 60;
  if (hours < 48) return hours + 'h' + (rem ? ' ' + rem + 'm' : '');
  var days = Math.floor(hours / 24);
  return days + 'd ' + (hours % 24) + 'h';
}

function forSoFar(at, now) {
  if (!(at > 0)) return '';
  return 'for ' + spanLen(at, now);
}

function signedMoney(amount) {
  var n = Number(amount) || 0;
  if (Math.abs(n) < 1) return '$0';
  return (n > 0 ? '+' : '−') + money(Math.abs(n));
}

function followSpan(rows, now) {
  var windowMs = 24 * 60 * 60 * 1000;
  var events = [];
  (rows || []).forEach(function (entry) {
    if (!countsTowardFill(entry)) return;
    var side = entrySide(entry);
    if (side !== 'bid' && side !== 'ask') return;
    var usd = entryFilled(entry);
    var at = Number(entry.at) || 0;
    if (!(usd > 0) || !(at > 0) || at > now) return;
    events.push({ at: at, side: side, usd: usd, price: entryPrice(entry), add: 1 });
    events.push({ at: at + windowMs, side: side, usd: usd, price: 0, add: 0 });
  });
  events.sort(function (a, b) {
    if (a.at !== b.at) return a.at - b.at;
    return a.add - b.add;
  });
  var bid = 0;
  var ask = 0;
  var side = '';
  var lastPrice = 0;
  var spans = [];
  var open = null;
  function sideNow() {
    var b = Math.round(bid);
    var a = Math.round(ask);
    if (!b && !a) return '';
    if (b === a) return 'neutral';
    return b > a ? 'bid' : 'ask';
  }
  function closeOpen(at) {
    if (!open) return;
    open.end = at;
    open.priceEnd = lastPrice;
    open.bidEnd = bid;
    open.askEnd = ask;
    spans.push(open);
    open = null;
  }
  events.forEach(function (event) {
    if (event.at > now) return;
    if (event.add) {
      if (event.side === 'bid') bid += event.usd;
      else ask += event.usd;
      if (event.price > 0) lastPrice = event.price;
    } else if (event.at < now) {
      if (event.side === 'bid') bid -= event.usd;
      else ask -= event.usd;
      if (bid < 0) bid = 0;
      if (ask < 0) ask = 0;
    } else return;
    var next = sideNow();
    if (next === side) {
      if (open) {
        open.priceEnd = lastPrice;
        open.bidEnd = bid;
        open.askEnd = ask;
      }
      return;
    }
    closeOpen(event.at);
    side = next;
    if (next !== 'bid' && next !== 'ask') return;
    open = {
      side: next,
      start: event.at,
      end: 0,
      priceStart: lastPrice,
      priceEnd: lastPrice,
      bidStart: bid,
      askStart: ask,
      bidEnd: bid,
      askEnd: ask
    };
  });
  if (open) {
    open.end = now;
    open.current = true;
    open.priceEnd = lastPrice;
    open.bidEnd = bid;
    open.askEnd = ask;
    spans.push(open);
  }
  var current = null;
  var previous = null;
  for (var i = spans.length - 1; i >= 0; i--) {
    if (spans[i].side !== 'bid' && spans[i].side !== 'ask') continue;
    if (!current) current = spans[i];
    else { previous = spans[i]; break; }
  }
  return { current: current, previous: previous };
}

function spanMove(span) {
  if (!span) return '';
  var from = Number(span.priceStart) || 0;
  var to = Number(span.priceEnd) || 0;
  if (from > 0 && to > 0) {
    var delta = to - from;
    var digits = Math.abs(delta) >= 100 ? 1 : 2;
    var body = Math.abs(delta).toFixed(digits);
    return formatPrice(from) + ' → ' + formatPrice(to) + ' ' + (delta > 0 ? '+' : delta < 0 ? '−' : '') + body;
  }
  return 'B ' + signedMoney((span.bidEnd || 0) - (span.bidStart || 0)) + ' S ' + signedMoney((span.askEnd || 0) - (span.askStart || 0));
}

function previousFollowText(span) {
  if (!span || !(span.end > span.start)) return '';
  var word = span.side === 'ask' ? 'Was sell' : 'Was buy';
  return word + ' ' + spanLen(span.start, span.end) + ' · ' + spanMove(span);
}

function sizeText(bid, ask) {
  return 'B ' + money(bid) + ' S ' + money(ask);
}

var SIGNAL_USD = 300000;
var largeSeen = {};
var signalHold = {};
try {
  var savedHold = JSON.parse(sessionStorage.getItem('loo-signal-hold') || '{}');
  largeSeen = (savedHold && savedHold.seen) || {};
  signalHold = (savedHold && savedHold.hold) || {};
} catch (err) {}

function saveSignalHold() {
  try { sessionStorage.setItem('loo-signal-hold', JSON.stringify({ seen: largeSeen, hold: signalHold })); } catch (err) {}
}

function addedOrderSize(entry) {
  return Math.max(entryInitial(entry) || 0, entryFilled(entry) || 0);
}

function addedIdentity(entry) {
  if (typeof LargeOrderAnnounce !== 'undefined' && LargeOrderAnnounce.orderIdentity) {
    var key = LargeOrderAnnounce.orderIdentity(entry);
    if (key) return key;
  }
  return [entry.symbol || '', entry.side || '', entry.price || '', entry.initialUsd || '', entry.at || ''].join('|');
}

function largeOrderArrived(symbol, rows) {
  if (!largeSeen[symbol]) largeSeen[symbol] = {};
  var seen = largeSeen[symbol];
  var known = !!signalHold[symbol];
  var arrived = false;
  var dirty = false;
  (rows || []).forEach(function (entry) {
    if (addedOrderSize(entry) <= SIGNAL_USD) return;
    var id = addedIdentity(entry);
    if (!id || seen[id]) return;
    seen[id] = true;
    dirty = true;
    if (known) arrived = true;
  });
  if (dirty) saveSignalHold();
  return arrived;
}

function canCall(side, bid, ask) {
  if (typeof LargeOrderAnnounce !== 'undefined' && LargeOrderAnnounce.directionCallable) {
    return LargeOrderAnnounce.directionCallable(side, bid, ask);
  }
  var amount = side === 'bid' ? Number(bid) || 0 : side === 'ask' ? Number(ask) || 0 : 0;
  return amount > 900000;
}

function watchFrame(symbol, frame, side, at, price, bid, ask) {
  if (!seenFrames[symbol]) seenFrames[symbol] = {};
  var mark = seenFrames[symbol][frame];
  var next = side || '';
  var level = Number(price) > 0 ? Number(price) : 0;
  var buyers = Number(bid) || 0;
  var sellers = Number(ask) || 0;
  var callable = canCall(next, buyers, sellers);
  if (!mark) {
    seenFrames[symbol][frame] = { side: next, at: 0, price: 0, bid: 0, ask: 0, called: callable };
    return '';
  }
  var sideChanged = mark.side !== next;
  var becameCallable = callable && !mark.called;
  if (!sideChanged && !becameCallable) return '';
  seenFrames[symbol][frame] = {
    side: next,
    at: callable ? at : 0,
    price: callable ? level : 0,
    bid: callable ? buyers : 0,
    ask: callable ? sellers : 0,
    called: callable
  };
  if (!callable) return '';
  var word = directionWord(next);
  if (!word || word === 'neutral') return '';
  var shown = formatPrice(level);
  return symbol + ' ' + frame + ' ' + word + ' ' + signalClock(at) + (shown !== '—' ? ' · ' + shown : '') + ' · ' + sizeText(buyers, sellers);
}

function frameStamp(symbol, frame) {
  var mark = seenFrames[symbol] && seenFrames[symbol][frame];
  if (!mark || !(mark.at > 0) || !mark.side) return '';
  return signalClock(mark.at);
}

function nextStep(side, bid, ask) {
  if (!canCall(side, bid, ask)) return '';
  var word = directionWord(side);
  if (!word || word === 'neutral') return '';
  return 'Can be ' + word;
}

function windowBox(reading, symbol, freshLabels) {
  var span = reading.windowSpan;
  var own = reading.own;
  var stamp = frameStamp(symbol, span.label);
  var box = el('div', 'box' + (own.side ? ' strong-' + own.side : '') + (freshLabels && freshLabels[span.label] ? ' fresh' : ''));
  box.appendChild(el('span', 'time', span.label + (stamp ? ' ' + stamp : '')));
  var who = own.side === 'bid' ? 'Buy' : own.side === 'ask' ? 'Sell' : own.side === 'neutral' ? 'Even' : 'No read';
  box.appendChild(el('b', 'who', who));
  var amts = el('span', 'amts');
  amts.appendChild(el('b', leadClass('bid', own.side), 'B ' + money(reading.parts.bid)));
  amts.appendChild(el('b', leadClass('ask', own.side), 'S ' + money(reading.parts.ask)));
  box.appendChild(amts);
  var big = reading.big || { bid: 0, ask: 0 };
  var bars = el('div', 'bars');
  var bigLead = big.bid > big.ask ? 'B ' + money(big.bid) : big.ask > big.bid ? 'S ' + money(big.ask) : '';
  var bigRow = el('div', 'bar-row');
  bigRow.appendChild(el('span', 'bar-name', bigLead ? 'Big ' + bigLead : 'Big'));
  bigRow.appendChild(shareBar(big.bid, big.ask));
  bars.appendChild(bigRow);
  var allRow = el('div', 'bar-row');
  allRow.appendChild(el('span', 'bar-name', 'All'));
  allRow.appendChild(shareBar(reading.parts.bid, reading.parts.ask));
  bars.appendChild(allRow);
  box.appendChild(bars);
  return box;
}

function notePrice(symbol, price) {
  var n = Number(price);
  var prior = priceMarks[symbol] || {};
  if (!(n > 0)) return prior.dir || '';
  var dir = prior.dir || '';
  if (prior.price > 0 && n > prior.price) dir = 'up';
  else if (prior.price > 0 && n < prior.price) dir = 'down';
  if (prior.price !== n || prior.dir !== dir) {
    priceMarks[symbol] = { price: n, dir: dir };
    saveMarks();
  }
  return dir;
}

function frameMap(readings) {
  var frames = {};
  readings.forEach(function (reading) {
    frames[reading.windowSpan.label] = { bid: reading.parts.bid, ask: reading.parts.ask };
  });
  return frames;
}

function psycheBlock(mind) {
  var box = el('div', 'psyche' + (mind.trap ? ' trap' : ''));
  box.appendChild(el('span', 'signal ' + (mind.side || ''), mind.signal));
  box.appendChild(el('span', 'invite ' + (mind.invite || ''), mind.line));
  return box;
}

function suggestionBlock(advice) {
  var box = el('div', 'advise ' + (advice.side || ''));
  box.appendChild(el('span', 'line', advice.line));
  return box;
}

function ideaBlock(plan) {
  var box = el('div', 'idea' + (plan.bias ? ' ' + plan.bias : ''));
  var play = (plan.bias === 'bid' ? 'Buy ' : 'Sell ')
    + formatPrice(plan.correctLow) + '-' + formatPrice(plan.correctHigh);
  var tp = plan.tp > 0 ? 'TP ' + formatPrice(plan.tp) : 'No TP';
  var sl = 'SL ' + formatPrice(plan.sl);
  box.appendChild(el('span', 'why', play + ' · ' + tp + ' · ' + sl));
  var support = plan.support > 0 ? 'Bid ' + formatPrice(plan.support) + ' ' + money(plan.supportUsd) : 'No bid';
  var resistance = plan.resistance > 0 ? 'Ask ' + formatPrice(plan.resistance) + ' ' + money(plan.resistanceUsd) : 'No ask';
  box.appendChild(el('span', 'levels', support + ' · ' + resistance));
  return box;
}

function appendBigs(parent, entries) {
  var bigs = biggestOrders(entries, 5);
  var line = el('div', 'top5');
  line.appendChild(el('b', 'head', 'Last 5 big'));
  if (!bigs.length) line.appendChild(el('span', 'none', 'None over $1M'));
  bigs.forEach(function (entry, index) {
    var price = formatPrice(entryPrice(entry));
    var item = el('span', (entrySide(entry) || '') + (index === 0 ? ' lead' : ''));
    item.appendChild(el('b', 'rank', String(index + 1)));
    item.appendChild(el('b', 'size', (sideWord(entry) || 'Order') + ' ' + money(entryFilled(entry))));
    item.appendChild(el('b', 'where', (price !== '—' ? price + ' ' : '') + signalClock(entry.at)));
    line.appendChild(item);
  });
  parent.appendChild(line);
  return bigs;
}

function bandOf(stats, title, className, readings, symbol, freshLabels) {
  if (!readings.length) return;
  var band = el('div', 'band');
  band.appendChild(el('div', 'band-title', title));
  var boxes = el('div', 'boxes ' + className);
  readings.forEach(function (reading) {
    boxes.appendChild(windowBox(reading, symbol, freshLabels));
  });
  band.appendChild(boxes);
  stats.appendChild(band);
}

function formatLevel(price) {
  var n = Number(price);
  if (!(n > 0)) return '—';
  if (n >= 1000) return formatPrice(n);
  var digits = n >= 100 ? 2 : n >= 1 ? 4 : 6;
  return n.toFixed(digits).replace(/0+$/, '').replace(/\.$/, '');
}

function shortAddress(address) {
  var text = String(address || '');
  if (text.length < 12) return text;
  return text.slice(0, 6) + '…' + text.slice(-4);
}

var keptWalletInput = null;

function walletAddressField(current) {
  var input = keptWalletInput;
  if (!input) {
    input = document.createElement('input');
    input.id = 'wallet-address';
    input.type = 'text';
    input.spellcheck = false;
    input.autocomplete = 'off';
    input.placeholder = '0x… or the Coinglass link';
    input.addEventListener('keydown', function (event) {
      if (event.key === 'Enter') {
        event.preventDefault();
        saveWalletField();
      }
    });
    input.addEventListener('change', saveWalletField);
    keptWalletInput = input;
  }
  if (document.activeElement !== input) input.value = current || '';
  return input;
}

function focusCoin(coin) {
  var name = String(coin || '').toLowerCase();
  if (name.charAt(0) === '@') name = name.slice(1);
  if (name === 'gold' || name === 'xau') return 'gold';
  if (name === 'silver' || name === 'xag') return 'silver';
  if (name === 'btc' || name === 'bitcoin') return 'btc';
  return '';
}

function marketLabel(market) {
  if (market === 'gold') return 'Gold';
  if (market === 'silver') return 'Silver';
  if (market === 'btc') return 'BTC';
  return '';
}

function spotlightBlock(spots) {
  var line = el('div', 'spotlight');
  [
    { key: 'gold', name: 'Gold' },
    { key: 'silver', name: 'Silver' },
    { key: 'btc', name: 'BTC' }
  ].forEach(function (item) {
    var spot = spots && spots[item.key] ? spots[item.key] : {};
    var chip = el('div', 'spot' + (spot.side ? ' ' + spot.side : ''));
    chip.appendChild(el('b', 'name', item.name));
    if (spot.side === 'bid') chip.appendChild(el('span', '', 'Buy ' + money(spot.buyUsd)));
    else if (spot.side === 'ask') chip.appendChild(el('span', '', 'Sell ' + money(spot.sellUsd)));
    else if (spot.side === 'neutral') chip.appendChild(el('span', '', 'Both ' + money((spot.buyUsd || 0) + (spot.sellUsd || 0))));
    else chip.appendChild(el('span', '', 'No latest'));
    line.appendChild(chip);
  });
  return line;
}

var EXNESS_ALIAS = {
  GOLD: 'XAUUSD', XAU: 'XAUUSD', SILVER: 'XAGUSD', XAG: 'XAGUSD',
  SP500: 'US500', US500: 'US500', SPX: 'US500',
  NASDAQ: 'USTEC', NAS100: 'USTEC', NDX: 'USTEC', US100: 'USTEC', USTEC: 'USTEC',
  DJI: 'US30', DJ30: 'US30', US30: 'US30', DOW: 'US30',
  JP225: 'JP225', NI225: 'JP225', NIKKEI: 'JP225',
  HK50: 'HK50', UK100: 'UK100', FTSE: 'UK100',
  DE30: 'DE30', DAX: 'DE30', GER40: 'DE30', FR40: 'FR40',
  AUS200: 'AUS200', STOXX50: 'STOXX50',
  CL: 'USOIL', WTI: 'USOIL', USOIL: 'USOIL', OIL: 'USOIL', CRUDE: 'USOIL',
  BRENTOIL: 'UKOIL', BRENT: 'UKOIL', UKOIL: 'UKOIL',
  NATGAS: 'XNGUSD', NG: 'XNGUSD',
  COPPER: 'XCUUSD', PLATINUM: 'XPTUSD', XPT: 'XPTUSD', PALLADIUM: 'XPDUSD', XPD: 'XPDUSD',
  EUR: 'EURUSD', GBP: 'GBPUSD', JPY: 'USDJPY', AUD: 'AUDUSD', NZD: 'NZDUSD',
  CAD: 'USDCAD', CHF: 'USDCHF',
  BTC: 'BTCUSD', BITCOIN: 'BTCUSD', ETH: 'ETHUSD'
};
var EXNESS_STOCKS = {
  AAPL: 1, ABBV: 1, ABT: 1, ADBE: 1, ADP: 1, AMD: 1, AMGN: 1, AMT: 1, AMZN: 1, ANT: 1,
  AVGO: 1, BA: 1, BABA: 1, BAC: 1, BEKE: 1, BIDU: 1, BIIB: 1, BILI: 1, BMY: 1,
  C: 1, CHTR: 1, CMCSA: 1, CME: 1, COST: 1, CSCO: 1, CSX: 1, CVS: 1,
  EBAY: 1, EDU: 1, EQIX: 1, F: 1, FTNT: 1, FUTU: 1,
  GILD: 1, GOOGL: 1, HD: 1, IBM: 1, INTC: 1, INTU: 1, ISRG: 1,
  JD: 1, JNJ: 1, JPM: 1, KO: 1, LI: 1, LIN: 1, LLY: 1, LMT: 1,
  MA: 1, MCD: 1, MDLZ: 1, META: 1, MMM: 1, MO: 1, MRK: 1, MS: 1, MSFT: 1,
  NFLX: 1, NIO: 1, NKE: 1, NTES: 1, NVDA: 1, ORCL: 1,
  PDD: 1, PEP: 1, PFE: 1, PG: 1, PM: 1, PYPL: 1,
  REGN: 1, SBUX: 1, SPCX: 1, T: 1, TAL: 1, TME: 1, TMO: 1, TMUS: 1, TSLA: 1, TSM: 1,
  UNH: 1, UPS: 1, V: 1, VIPS: 1, VRTX: 1, VZ: 1, WFC: 1, WMT: 1, XOM: 1, XPEV: 1, YUMC: 1, ZTO: 1
};

function exnessOf(coin) {
  var name = String(coin || '').toLowerCase();
  if (name.charAt(0) === '@') name = name.slice(1);
  var key = name.toUpperCase();
  if (EXNESS_ALIAS[key]) return EXNESS_ALIAS[key];
  if (EXNESS_STOCKS[key]) return key;
  return '';
}

function sideNames(items, side) {
  return (items || []).filter(function (coin) {
    if (!coin || !exnessOf(coin.coin)) return false;
    return side === 'bid' ? coin.buyUsd > 0 : coin.sellUsd > 0;
  }).sort(function (a, b) {
    var left = side === 'bid' ? a.buyUsd : a.sellUsd;
    var right = side === 'bid' ? b.buyUsd : b.sellUsd;
    return right - left;
  });
}

function hedgePairs(items) {
  var map = {};
  (items || []).forEach(function (coin) {
    var name = exnessOf(coin.coin);
    if (!name) return;
    if (!map[name]) map[name] = { name: name, buyUsd: 0, sellUsd: 0 };
    map[name].buyUsd += Number(coin.buyUsd) || 0;
    map[name].sellUsd += Number(coin.sellUsd) || 0;
  });
  return Object.keys(map).map(function (key) { return map[key]; }).sort(function (a, b) {
    function near(row) {
      if (!(row.buyUsd > 0) || !(row.sellUsd > 0)) return -1;
      return Math.min(row.buyUsd, row.sellUsd) / Math.max(row.buyUsd, row.sellUsd);
    }
    var an = near(a);
    var bn = near(b);
    if ((an >= 0) !== (bn >= 0)) return bn >= 0 ? 1 : -1;
    if (an >= 0 && bn >= 0 && Math.abs(bn - an) > 0.02) return bn - an;
    return (b.buyUsd + b.sellUsd) - (a.buyUsd + a.sellUsd);
  });
}

function exnessCopy(items) {
  var rows = hedgePairs(items);
  if (!rows.length) return 'Sell\nNone\n\nBuy\nNone';
  return rows.map(function (row) {
    return (row.sellUsd > 0 ? money(row.sellUsd) : '—') + '  ' + row.name + '  ' + (row.buyUsd > 0 ? money(row.buyUsd) : '—');
  }).join('\n');
}

function copyPlain(text) {
  var area = document.createElement('textarea');
  area.value = text;
  area.setAttribute('readonly', '');
  area.style.position = 'fixed';
  area.style.left = '-9999px';
  document.body.appendChild(area);
  area.select();
  var ok = false;
  try { ok = document.execCommand('copy'); } catch (err) { ok = false; }
  document.body.removeChild(area);
  return ok;
}

function hedgeBoard(items) {
  var board = el('div', 'hedge');
  board.appendChild(el('b', 'head ask', 'Sell'));
  board.appendChild(el('b', 'head', 'Pair'));
  board.appendChild(el('b', 'head bid', 'Buy'));
  var rows = hedgePairs(items);
  if (!rows.length) {
    board.appendChild(el('span', 'none', 'None'));
    return board;
  }
  rows.forEach(function (row) {
    var both = row.buyUsd > 0 && row.sellUsd > 0;
    var sell = el('span', 'ask' + (both ? ' pair' : ''));
    sell.textContent = row.sellUsd > 0 ? money(row.sellUsd) : '—';
    var name = el('span', 'name' + (both ? ' pair' : ''));
    name.textContent = row.name;
    var buy = el('span', 'bid' + (both ? ' pair' : ''));
    buy.textContent = row.buyUsd > 0 ? money(row.buyUsd) : '—';
    board.appendChild(sell);
    board.appendChild(name);
    board.appendChild(buy);
  });
  return board;
}

var dockMode = 'follow';
try {
  var savedDock = sessionStorage.getItem('loo-dock-mode');
  dockMode = savedDock === 'book' || savedDock === 'last' ? savedDock : 'follow';
  if (sessionStorage.getItem('loo-third-mode') === 'last' && dockMode === 'follow') dockMode = 'last';
} catch (err) {}

var columnHidden = {};
try { columnHidden = JSON.parse(sessionStorage.getItem('loo-hidden-cols') || '{}') || {}; } catch (err) { columnHidden = {}; }

var lastMin = 300000;
try {
  var savedMin = Number(sessionStorage.getItem('loo-last-min'));
  if (savedMin > 0) lastMin = savedMin;
} catch (err) {}

function hiddenSymbols() {
  return ['XAU', 'XAG', 'BTC'].filter(function (symbol) { return columnHidden[symbol]; });
}

function publishColumns() {
  ask({
    type: 'columns',
    hidden: hiddenSymbols(),
    last: dockMode === 'last' && !columnHidden.wallet,
    book: dockMode === 'book' && !columnHidden.wallet
  }).catch(function () {});
}

function setDockMode(mode) {
  dockMode = mode === 'book' ? 'book' : mode === 'last' ? 'last' : 'follow';
  try { sessionStorage.setItem('loo-dock-mode', dockMode); } catch (err) {}
  publishColumns();
  if (dockMode === 'book' && !columnHidden.wallet) {
    var address = (pageWallet && pageWallet.address) || (keptWalletInput && keptWalletInput.value) || '';
    if (address) readAccount(address, true);
  }
  if (dockMode === 'last' && !columnHidden.wallet) {
    ask({ type: 'fetch-symbols', symbols: ['XAU', 'XAG'] }).then(show).catch(function () {});
  }
  if (latest) render(latest);
}

function setColumnHidden(key, hidden) {
  if (hidden) columnHidden[key] = true;
  else delete columnHidden[key];
  try { sessionStorage.setItem('loo-hidden-cols', JSON.stringify(columnHidden)); } catch (err) {}
  publishColumns();
  if (!hidden && key === 'wallet' && dockMode === 'book') {
    var address = (pageWallet && pageWallet.address) || (keptWalletInput && keptWalletInput.value) || '';
    if (address) readAccount(address, true);
  }
  if (!hidden && key === 'wallet' && dockMode === 'last') {
    ask({ type: 'fetch-symbols', symbols: ['XAU', 'XAG'] }).then(show).catch(function () {});
  }
  if (latest) render(latest);
}

function minButton(key) {
  var button = el('button', 'min-col', 'Min');
  button.type = 'button';
  button.title = 'Hide this column';
  button.addEventListener('click', function (event) {
    event.preventDefault();
    event.stopPropagation();
    setColumnHidden(key, true);
  });
  return button;
}

function miniColumn(key, label) {
  var column = el('section', 'column mini');
  column.dataset.col = key;
  var button = el('button', 'restore', label);
  button.type = 'button';
  button.title = 'Show this column';
  button.addEventListener('click', function () { setColumnHidden(key, false); });
  column.appendChild(button);
  return column;
}

var lastBook = { XAU: [], XAG: [] };
try {
  var savedLast = JSON.parse(sessionStorage.getItem('loo-last-fills') || '{}');
  if (savedLast && Array.isArray(savedLast.XAU)) lastBook.XAU = savedLast.XAU;
  if (savedLast && Array.isArray(savedLast.XAG)) lastBook.XAG = savedLast.XAG;
} catch (err) {}

function parseMin(text) {
  var raw = String(text || '').replace(/[$,\s]/g, '').toLowerCase();
  var n = parseFloat(raw);
  if (!(n > 0)) return 0;
  if (/m$/.test(raw)) return n * 1000000;
  if (/k$/.test(raw)) return n * 1000;
  return n;
}

function setLastMin(text) {
  var n = parseMin(text);
  if (!(n > 0)) return;
  lastMin = n;
  try { sessionStorage.setItem('loo-last-min', String(lastMin)); } catch (err) {}
  ['XAU', 'XAG'].forEach(function (symbol) {
    lastBook[symbol] = (lastBook[symbol] || []).filter(function (row) { return row.usd > lastMin; });
  });
  try { sessionStorage.setItem('loo-last-fills', JSON.stringify(lastBook)); } catch (err) {}
  if (latest) render(latest);
}

function lastMinField() {
  var label = el('label', 'last-min');
  label.appendChild(el('span', '', 'Min'));
  var input = document.createElement('input');
  input.id = 'last-min';
  input.type = 'text';
  input.value = String(lastMin);
  input.spellcheck = false;
  input.addEventListener('change', function () { setLastMin(input.value); });
  input.addEventListener('keydown', function (event) {
    if (event.key === 'Enter') {
      event.preventDefault();
      setLastMin(input.value);
    }
  });
  label.appendChild(input);
  return label;
}

function fillIdentity(entry) {
  if (typeof LargeOrderAnnounce !== 'undefined' && LargeOrderAnnounce.eventKey) {
    var key = LargeOrderAnnounce.eventKey(entry);
    if (key) return key;
  }
  return [entry.symbol || '', entry.at || '', entry.side || '', entry.price || '', entry.filledUsd || ''].join('|');
}

function fillClock(at) {
  var date = new Date(at);
  return two(date.getHours()) + ':' + two(date.getMinutes()) + ':' + two(date.getSeconds());
}

function recordLastFills(entries) {
  if (dockMode !== 'last' || columnHidden.wallet) return;
  ['XAU', 'XAG'].forEach(function (symbol) {
    var list = (lastBook[symbol] || []).filter(function (row) { return row.usd > lastMin; });
    var index = {};
    list.forEach(function (row, i) { index[row.key] = i; });
    (entries || []).forEach(function (entry) {
      if (!entry || entry.symbol !== symbol || !countsTowardFill(entry)) return;
      var usd = entryFilled(entry);
      var at = Number(entry.at) || 0;
      if (!(usd > lastMin) || !(at > 0)) return;
      var key = fillIdentity(entry);
      var hit = index[key];
      if (hit == null) {
        index[key] = list.length;
        list.push({ key: key, at: at, usd: usd, side: entrySide(entry) });
      } else if (usd >= list[hit].usd) {
        list[hit].usd = usd;
        list[hit].at = at;
        list[hit].side = entrySide(entry);
      }
    });
    list.sort(function (a, b) { return b.at - a.at; });
    lastBook[symbol] = list.slice(0, 30);
  });
  try { sessionStorage.setItem('loo-last-fills', JSON.stringify(lastBook)); } catch (err) {}
}

var lastHidden = {};
try {
  var savedLastHidden = JSON.parse(sessionStorage.getItem('loo-last-shut') || '{}');
  if (savedLastHidden && savedLastHidden.XAU) lastHidden.XAU = true;
  if (savedLastHidden && savedLastHidden.XAG) lastHidden.XAG = true;
} catch (err) {}

function setLastHidden(symbol, hidden) {
  if (hidden) lastHidden[symbol] = true;
  else delete lastHidden[symbol];
  try { sessionStorage.setItem('loo-last-shut', JSON.stringify(lastHidden)); } catch (err) {}
  if (latest) render(latest);
}

function lastToggle(symbol) {
  var hidden = !!lastHidden[symbol];
  var button = el('button', 'last-toggle' + (hidden ? ' off' : ''), (hidden ? 'Show ' : 'Hide ') + symbol);
  button.type = 'button';
  button.addEventListener('click', function () { setLastHidden(symbol, !hidden); });
  return button;
}

function lastList(symbol, name) {
  var col = el('div', 'last-col');
  col.appendChild(el('b', 'head', symbol + ' ' + name));
  col.appendChild(el('span', 'labels', 'Time    Filled'));
  var rows = (lastBook[symbol] || []).filter(function (row) { return row.usd > lastMin; });
  if (!rows.length) {
    col.appendChild(el('div', 'empty', 'None over min'));
    return col;
  }
  rows.forEach(function (row) {
    var line = el('div', 'fill ' + (row.side || '') + (row.usd > 1000000 ? ' million' : ''));
    line.appendChild(el('span', 'when', fillClock(row.at)));
    line.appendChild(el('b', 'usd', money(row.usd)));
    col.appendChild(line);
  });
  return col;
}

function lastBoard() {
  var wrap = el('div', 'last-wrap');
  wrap.appendChild(lastMinField());
  var xauOff = !!lastHidden.XAU;
  var xagOff = !!lastHidden.XAG;
  var board = el('div', 'last-board' + (xauOff && xagOff ? ' none' : xauOff ? ' only-right' : xagOff ? ' only-left' : ' both'));
  if (!xauOff) board.appendChild(lastList('XAU', 'Gold'));
  var mid = el('div', 'last-split');
  mid.appendChild(lastToggle('XAU'));
  mid.appendChild(lastToggle('XAG'));
  board.appendChild(mid);
  if (!xagOff) board.appendChild(lastList('XAG', 'Silver'));
  wrap.appendChild(board);
  return wrap;
}

function dockSwitch() {
  var bar = el('div', 'dock-switch');
  [['follow', 'Follow'], ['book', 'Book'], ['last', 'Last']].forEach(function (item) {
    var button = el('button', 'dock-mode' + (dockMode === item[0] ? ' on' : ''), item[1]);
    button.type = 'button';
    button.addEventListener('click', function () { setDockMode(item[0]); });
    bar.appendChild(button);
  });
  return bar;
}

function signalResult(group, marketPrice) {
  var move = workedFigure(group, marketPrice);
  if (!move) return '';
  if (move.charAt(0) === '+') return 'win';
  if (move.charAt(0) === '-') return 'loss';
  return 'flat';
}

function successBoard(rows) {
  var box = el('div', 'success');
  var wins = 0;
  var losses = 0;
  var total = 0;
  var lines = [];
  (rows || []).forEach(function (row) {
    var pairWins = 0;
    var pairTotal = 0;
    (row.signals || []).forEach(function (group) {
      var result = signalResult(group, row.price);
      if (!result) return;
      pairTotal += 1;
      total += 1;
      if (result === 'win') {
        pairWins += 1;
        wins += 1;
      } else if (result === 'loss') losses += 1;
    });
    lines.push(row.symbol + ' ' + (pairTotal ? pairWins + '/' + pairTotal : '—'));
  });
  var rate = total ? Math.round((wins / total) * 100) : 0;
  var tone = wins > losses ? ' win' : losses > wins ? ' loss' : '';
  box.appendChild(el('b', 'head', 'Success'));
  box.appendChild(el('b', 'rate' + tone, total ? wins + ' of ' + total + ' worked · ' + rate + '%' : 'No signal result yet'));
  box.appendChild(el('span', 'pairs', lines.join('   ')));
  return box;
}

function followBoard(rows) {
  var board = el('div', 'follow-board');
  if (!rows || !rows.length) {
    board.appendChild(el('div', 'empty', 'No follow yet'));
    return board;
  }
  rows.forEach(function (row) {
    var word = followWord(row.side) || (row.side === 'neutral' ? 'Neutral' : 'No read');
    var card = el('div', 'follow-card' + (row.side ? ' strong-' + row.side : ''));
    card.appendChild(el('span', 'pair', row.symbol + ' ' + row.name + '  ' + formatPrice(row.price)));
    card.appendChild(el('b', 'action', word + (row.ago ? ' · ' + row.ago : '')));
    if (row.prior) card.appendChild(el('span', 'prior', row.prior));
    card.appendChild(el('span', 'amts', 'B ' + money(row.bid) + '   S ' + money(row.ask)));
    var bigSide = row.bigBid > row.bigAsk ? 'B' : row.bigAsk > row.bigBid ? 'S' : '—';
    var allSide = row.bid > row.ask ? 'B' : row.ask > row.bid ? 'S' : '—';
    card.appendChild(el('span', 'bias', 'Big ' + bigSide + ' · All ' + allSide));
    board.appendChild(card);
  });
  return board;
}

function walletColumn(wallet, follows) {
  var column = el('section', 'column');
  var stats = el('div', 'stats');
  var tools = el('div', 'col-tools');
  tools.appendChild(minButton('wallet'));
  stats.appendChild(tools);
  stats.appendChild(dockSwitch());
  if (dockMode === 'last') {
    stats.classList.add('last-mode');
    stats.appendChild(lastBoard());
    column.appendChild(stats);
    column.appendChild(el('div', 'orders'));
    return column;
  }
  if (dockMode !== 'book') {
    stats.classList.add('follow-mode');
    stats.appendChild(successBoard(follows));
    stats.appendChild(followBoard(follows));
    column.appendChild(stats);
    column.appendChild(el('div', 'orders'));
    return column;
  }
  var entry = el('label', 'wallet-entry');
  entry.appendChild(el('span', '', 'Account'));
  entry.appendChild(walletAddressField(wallet.address || ''));
  stats.appendChild(entry);
  var copy = el('button', 'copy-exness', 'Copy Exness');
  copy.type = 'button';
  copy.addEventListener('click', function () {
    var ok = copyPlain(exnessCopy(wallet.items || []));
    copy.textContent = ok ? 'Copied' : 'Copy failed';
  });
  stats.appendChild(copy);
  if (wallet.error) stats.appendChild(el('div', 'wallet-error', wallet.error));
  else if (wallet.address && !(wallet.at > 0)) stats.appendChild(el('div', 'empty', 'Reading his orders…'));
  if (!wallet.address) {
    stats.appendChild(el('div', 'empty', 'Paste his 0x address, then press Enter.'));
    column.appendChild(stats);
    column.appendChild(el('div', 'orders'));
    return column;
  }
  column.appendChild(stats);
  var items = wallet.items || [];
  var orders = el('div', 'orders books');
  orders.appendChild(hedgeBoard(items));
  column.appendChild(orders);
  return column;
}

function fitWallet() {
  var books = document.querySelector('#wallet-dock .books');
  if (!books || !(books.clientHeight > 0)) return;
  var size = 11;
  books.style.fontSize = size + 'px';
  var guard = 0;
  while (guard < 16 && books.scrollHeight > books.clientHeight + 1 && size > 7) {
    size -= 0.5;
    books.style.fontSize = size + 'px';
    guard += 1;
  }
}

var forceWalletPaint = false;

function paintWallet(wallet, follows) {
  var dock = document.getElementById('wallet-dock');
  if (!dock) return;
  if (columnHidden.wallet) {
    var mini = miniColumn('wallet', 'His');
    dock.className = mini.className;
    dock.dataset.col = 'wallet';
    dock.replaceChildren.apply(dock, Array.prototype.slice.call(mini.childNodes));
    return;
  }
  var input = document.getElementById('wallet-address');
  var minInput = document.getElementById('last-min');
  var focused = (input && document.activeElement === input) || (minInput && document.activeElement === minInput);
  if (focused && !forceWalletPaint) return;
  var draft = input ? input.value : '';
  var selStart = input ? input.selectionStart : 0;
  var selEnd = input ? input.selectionEnd : 0;
  var restoreFocus = !!(focused && forceWalletPaint);
  forceWalletPaint = false;
  var column = walletColumn(wallet, follows);
  dock.className = column.className;
  dock.replaceChildren.apply(dock, Array.prototype.slice.call(column.childNodes));
  var field = document.getElementById('wallet-address');
  if (restoreFocus && field) {
    field.value = draft;
    field.focus();
    if (typeof selStart === 'number' && field.setSelectionRange) field.setSelectionRange(selStart, selEnd);
  }
}

var scrollMarks = {};

function columnKey(column) {
  if (!column) return '';
  if (column.id === 'wallet-dock') return 'wallet';
  var pair = column.querySelector('.call .pair');
  return pair ? pair.textContent : '';
}

function readScrolls() {
  document.querySelectorAll('.column').forEach(function (column) {
    var key = columnKey(column);
    if (!key) return;
    var stats = column.querySelector('.stats');
    var orders = column.querySelector('.orders');
    scrollMarks[key] = {
      stats: stats ? stats.scrollTop : 0,
      orders: orders ? orders.scrollTop : 0
    };
  });
}

function writeScrolls() {
  document.querySelectorAll('.column').forEach(function (column) {
    var mark = scrollMarks[columnKey(column)];
    if (!mark) return;
    var stats = column.querySelector('.stats');
    var orders = column.querySelector('.orders');
    if (stats) stats.scrollTop = mark.stats || 0;
    if (orders) orders.scrollTop = mark.orders || 0;
  });
}

var splitMarks = {};
var splitDrag = null;

function loadSplits() {
  try {
    splitMarks = JSON.parse(sessionStorage.getItem('loo-splits') || '{}') || {};
  } catch (err) {
    splitMarks = {};
  }
}

function saveSplits() {
  try { sessionStorage.setItem('loo-splits', JSON.stringify(splitMarks)); } catch (err) {}
}

var paneShut = {};

function loadOrdersOpen() {
  paneShut = {};
  try {
    var raw = sessionStorage.getItem('loo-orders-open') || '';
    if (raw === '0') {
      PAIRS.forEach(function (pair) { paneShut[pair.symbol + ' ' + pair.name] = true; });
      return;
    }
    var parsed = raw.charAt(0) === '{' ? JSON.parse(raw) : {};
    Object.keys(parsed || {}).forEach(function (key) {
      if (parsed[key] === false) paneShut[key] = true;
    });
  } catch (err) {
    paneShut = {};
  }
}

function saveOrdersOpen() {
  var out = {};
  Object.keys(paneShut).forEach(function (key) {
    if (paneShut[key]) out[key] = false;
  });
  try { sessionStorage.setItem('loo-orders-open', JSON.stringify(out)); } catch (err) {}
}

function anyPaneOpen() {
  return PAIRS.some(function (pair) { return !paneShut[pair.symbol + ' ' + pair.name]; });
}

function syncOrdersButton() {
  var button = document.getElementById('orders-toggle');
  if (!button) return;
  button.textContent = anyPaneOpen() ? 'Hide lists' : 'Show lists';
}

function togglePane(key, open) {
  if (!key || key === 'wallet') return;
  if (open) delete paneShut[key];
  else paneShut[key] = true;
  if (open) splitMarks[key] = 70;
  saveSplits();
  saveOrdersOpen();
  syncOrdersButton();
  applySplits();
}

function applySplits() {
  document.querySelectorAll('.column').forEach(function (column) {
    var key = columnKey(column);
    var stats = column.querySelector('.stats');
    var orders = column.querySelector('.orders');
    if (!key || !stats || !orders) return;
    if (key === 'wallet') {
      column.classList.remove('orders-shut');
      var followMode = stats.classList.contains('follow-mode');
      var lastMode = stats.classList.contains('last-mode');
      stats.style.flex = followMode || lastMode ? '1 1 auto' : '0 0 auto';
      stats.style.overflow = lastMode ? 'auto' : followMode ? 'hidden' : 'visible';
      orders.style.display = '';
      orders.style.overflow = 'hidden';
      var walletBar = column.querySelector('.pane-bar');
      if (walletBar) walletBar.remove();
      return;
    }
    var shut = !!paneShut[key];
    if (shut) {
      column.classList.add('orders-shut');
      stats.style.flex = '1 1 auto';
      orders.style.display = 'none';
    } else {
      column.classList.remove('orders-shut');
      orders.style.display = '';
      var pct = Number(splitMarks[key]);
      if (!(pct >= 18 && pct <= 82)) pct = 70;
      stats.style.flex = '0 0 ' + pct + '%';
      orders.style.flex = '1 1 auto';
    }
    var bar = column.querySelector('.pane-bar');
    if (!bar) {
      bar = document.createElement('div');
      bar.className = 'pane-bar';
      var button = document.createElement('button');
      button.type = 'button';
      button.className = 'pane-toggle';
      button.addEventListener('click', function (event) {
        event.preventDefault();
        event.stopPropagation();
        togglePane(key, !!paneShut[key]);
      });
      var grip = document.createElement('div');
      grip.className = 'split';
      grip.title = 'Drag to resize';
      bar.appendChild(button);
      bar.appendChild(grip);
      column.insertBefore(bar, orders);
    }
    var label = bar.querySelector('.pane-toggle');
    if (label) label.textContent = shut ? 'Show' : 'Hide';
  });
}

function render(data) {
  if (splitDrag) return;
  readScrolls();
  if (data && data.settings) setBiasHours(data.settings.biasHours);
  var entries = onceEach((data && data.status && data.status.transcript) || []);
  if (data && data.cleared) {
    heldRows = {};
    todayHold = {};
    biasSeen = {};
    saveBias();
  }
  var now = Date.now();
  var biasNow = {};
  PAIRS.forEach(function (pair) {
    var sample = keepRows(pair.symbol, entries.filter(function (entry) { return entry.symbol === pair.symbol; }));
    var book = biasBook(sample, now);
    biasNow[pair.symbol] = { book: book, fresh: noteBiasOrders(pair.symbol, book.keys) };
  });
  var wallet = shownWallet(data);
  var root = document.getElementById('document');
  var prices = (data && data.status && data.status.prices) || {};
  root.replaceChildren();
  var today = document.getElementById('today');
  if (today) {
    today.className = 'today';
    today.replaceChildren();
    PAIRS.forEach(function (pair) {
      if (columnHidden[pair.symbol]) {
        var hiddenChip = el('div', 'chip');
        hiddenChip.appendChild(el('span', '', pair.symbol));
        hiddenChip.appendChild(el('b', '', 'Hidden'));
        today.appendChild(hiddenChip);
        return;
      }
      var dayFresh = entries.filter(function (entry) { return entry.symbol === pair.symbol; });
      keepRows(pair.symbol, dayFresh);
      var day = biasNow[pair.symbol].book;
      var side = heldTodaySide(pair.symbol, day.bid, day.ask, biasNow[pair.symbol].fresh);
      var follow = followWord(side);
      var ago = follow && todayHold[pair.symbol] && todayHold[pair.symbol].at ? forSoFar(todayHold[pair.symbol].at, now) : '';
      var chip = el('div', 'chip' + (side ? ' strong-' + side : '') + (follow ? ' follow' : ''));
      chip.appendChild(el('span', '', pair.symbol));
      chip.appendChild(el('b', '', follow ? follow + (ago ? ' · ' + ago : '') : expectWord(side)));
      chip.appendChild(el('span', '', biasLabel() + '  B ' + money(day.bid) + '  S ' + money(day.ask)));
      today.appendChild(chip);
    });
    var walletItems = columnHidden.wallet ? [] : (wallet.items || []);
    var walletChip = el('div', 'chip');
    walletChip.appendChild(el('span', '', 'His'));
    walletChip.appendChild(el('b', '', columnHidden.wallet ? 'Hidden' : sideNames(walletItems, 'ask').length + ' sell · ' + sideNames(walletItems, 'bid').length + ' buy'));
    today.appendChild(walletChip);
  }
  var follows = [];
  if (dockMode === 'last' && !columnHidden.wallet) recordLastFills(entries);
  PAIRS.forEach(function (pair) {
    if (columnHidden[pair.symbol]) {
      root.appendChild(miniColumn(pair.symbol, pair.symbol));
      return;
    }
    var freshRows = entries.filter(function (entry) { return entry.symbol === pair.symbol; });
    var rows = keepRows(pair.symbol, freshRows);
    var signalRefresh = !signalHold[pair.symbol] || largeOrderArrived(pair.symbol, rows);
    var readings = WINDOWS.map(function (windowSpan) {
      var parts = windowParts(rows, now, windowSpan.ms);
      var own = strengthOf({ bid: parts.bid, ask: parts.ask });
      var frozenSide = !signalRefresh && signalHold[pair.symbol] && signalHold[pair.symbol].sides
        ? signalHold[pair.symbol].sides[windowSpan.label]
        : undefined;
      if (frozenSide !== undefined) own = { side: frozenSide, bid: parts.bid, ask: parts.ask };
      return {
        windowSpan: windowSpan,
        parts: parts,
        own: own,
        big: windowBig(rows, now, windowSpan.ms),
        line: ''
      };
    });
    var today = biasNow[pair.symbol].book;
    var followSide = heldTodaySide(pair.symbol, today.bid, today.ask, biasNow[pair.symbol].fresh);
    readings.forEach(function (reading) {
      reading.own = { side: followSide, bid: reading.parts.bid, ask: reading.parts.ask };
    });
    var h24 = null;
    readings.forEach(function (reading) {
      if (reading.windowSpan.label === '24h') h24 = reading;
    });
    var follow = followWord(followSide);
    var columnCls = followSide === 'bid' ? 'long' : followSide === 'ask' ? 'short' : followSide === 'neutral' ? 'neutral' : '';
    var column = el('section', 'column' + (columnCls ? ' ' + columnCls : ''));
    var stats = el('div', 'stats');
    var tools = el('div', 'col-tools');
    tools.appendChild(minButton(pair.symbol));
    stats.appendChild(tools);
    var call = el('div', 'call' + (followSide ? ' strong-' + followSide : '') + (follow ? ' follow' : ''));
    call.appendChild(el('span', 'pair', pair.symbol + ' ' + pair.name));
    call.appendChild(el('span', 'price', formatPrice(prices[pair.symbol])));
    var followed = noteDirection(pair.symbol, followSide || '', todayHold[pair.symbol] && todayHold[pair.symbol].at ? todayHold[pair.symbol].at : now);
    var followedFor = follow && todayHold[pair.symbol] && todayHold[pair.symbol].at ? forSoFar(todayHold[pair.symbol].at, now) : '';
    var priorText = todayHold[pair.symbol] && todayHold[pair.symbol].previous
      ? 'Was ' + (todayHold[pair.symbol].previous === 'ask' ? 'sell' : 'buy')
      : '';
    follows.push({
      symbol: pair.symbol,
      name: pair.name,
      price: prices[pair.symbol],
      side: followSide,
      ago: followedFor,
      prior: priorText,
      bid: today.bid,
      ask: today.ask,
      bigBid: h24 && h24.big ? h24.big.bid : 0,
      bigAsk: h24 && h24.big ? h24.big.ask : 0,
      signals: millionFill(rows).slice(0, 5)
    });
    call.appendChild(el('b', 'action', (follow || (followSide === 'neutral' ? 'Neutral' : 'No read')) + (followedFor ? ' · ' + followedFor : '')));
    call.appendChild(el('b', 'next', biasLabel()));
    call.appendChild(el('span', 'stamp', biasLabel()));
    var callAmts = el('span', 'amts');
    callAmts.appendChild(el('b', leadClass('bid', followSide), 'B ' + money(today.bid)));
    callAmts.appendChild(el('b', leadClass('ask', followSide), 'S ' + money(today.ask)));
    call.appendChild(callAmts);
    call.appendChild(el('b', 'history', priorText || directionHistory(followed)));
    stats.appendChild(call);
    var plan = typeof LargeOrderAnnounce !== 'undefined' && LargeOrderAnnounce.tradeIdea
      ? LargeOrderAnnounce.tradeIdea(pair.symbol, rows, now, prices[pair.symbol])
      : null;
    var dayFrames = {};
    WINDOWS.forEach(function (span) { dayFrames[span.label] = { bid: today.bid, ask: today.ask }; });
    if (typeof LargeOrderAnnounce !== 'undefined' && LargeOrderAnnounce.psyche) {
      var mind = LargeOrderAnnounce.psyche({
        frames: dayFrames,
        priceDir: '',
        price: prices[pair.symbol],
        plan: plan
      });
      stats.appendChild(psycheBlock(mind));
      if (LargeOrderAnnounce.advise) {
        var advice = LargeOrderAnnounce.advise({
          frames: dayFrames,
          priceDir: '',
          price: prices[pair.symbol],
          plan: plan
        });
        stats.appendChild(suggestionBlock(advice));
      }
    }
    if (plan) stats.appendChild(ideaBlock(plan));
    var todayBigs = appendBigs(stats, rows);
    var topWall = orderRepeatKey(todayBigs[0]);
    var bigUsed = false;
    var million = millionFill(rows);
    var memory = noteSignal(pair.symbol, million);
    if (memory && (memory.now || memory.last)) stats.appendChild(millionBlock(memory));
    if (million.length) stats.appendChild(workedBlock(million, prices[pair.symbol]));
    function inBand(name) {
      return readings.filter(function (reading) { return reading.windowSpan.band === name; });
    }
    var freshLabels = {};
    bandOf(stats, 'Longer', 'long', inBand('longer'), pair.symbol, freshLabels);
    bandOf(stats, 'Now', 'tight', inBand('now'), pair.symbol, freshLabels);
    bandOf(stats, 'Minutes', 'tight', inBand('minutes'), pair.symbol, freshLabels);
    bandOf(stats, 'Hours', 'tight', inBand('hours'), pair.symbol, freshLabels);
    var lastFill = latestFilled(rows);
    var fillLine = el('div', 'fact');
    fillLine.appendChild(el('span', '', 'Fill'));
    fillLine.appendChild(el('b', sideClass(lastFill), lastFill
      ? [minuteLabel(lastFill.at), sideWord(lastFill), formatPrice(entryPrice(lastFill)), money(entryFilled(lastFill))].filter(Boolean).join(' ')
      : '—'));
    stats.appendChild(fillLine);
    column.appendChild(stats);

    var orders = el('div', 'orders');
    if (!rows.length) {
      orders.appendChild(el('div', 'empty', 'No orders yet'));
    } else {
      var groups = {};
      var order = [];
      rows.slice().sort(function (a, b) { return b.at - a.at; }).forEach(function (entry) {
        var key = minuteKey(entry.at);
        if (!groups[key]) {
          groups[key] = [];
          order.push(key);
        }
        groups[key].push(entry);
      });
      order.forEach(function (key) {
        var group = groups[key];
        var minuteTotals = sumSides(group);
        var minuteStrength = strengthOf(minuteTotals);
        var title = el('div', 'minute-head' + (minuteStrength.side ? ' strong-' + minuteStrength.side : ''));
        title.appendChild(el('h3', '', minuteLabel(group[0].at)));
        var bidText = el('b', leadClass('bid', minuteStrength.side), 'Bid ' + money(minuteTotals.bid));
        var askText = el('b', leadClass('ask', minuteStrength.side), 'Ask ' + money(minuteTotals.ask));
        var totalsLine = el('h3');
        totalsLine.appendChild(bidText);
        totalsLine.appendChild(document.createTextNode(' · '));
        totalsLine.appendChild(askText);
        title.appendChild(totalsLine);
        orders.appendChild(title);
        group.forEach(function (entry) {
          var kind = entry.kind === 'cancelled' ? 'Cancel'
            : entry.kind === 'partial' ? 'Partial'
            : entry.kind === 'test' ? 'Test'
            : 'Fill';
          var side = entrySide(entry);
          var clock = new Date(entry.at);
          var markBig = !bigUsed && topWall && orderRepeatKey(entry) === topWall;
          if (markBig) bigUsed = true;
          var row = el('div', 'row ' + (entry.kind || 'filled') + (side ? ' ' + side : '') +
            (markBig ? ' big-hit' : ''));
          row.appendChild(el('span', '', two(clock.getHours()) + ':' + two(clock.getMinutes()) + ' ' +
            (sideWord(entry) || kind) + (entry.exchange ? ' ' + entry.exchange : '')));
          row.appendChild(el('span', 'filled-amount', formatPrice(entryPrice(entry)) + ' ' + money(entryFilled(entry))));
          orders.appendChild(row);
        });
      });
    }
    column.appendChild(orders);
    root.appendChild(column);
  });
  paintWallet(wallet, follows);
  var shown = 0;
  PAIRS.forEach(function (pair) { shown += (heldRows[pair.symbol] || []).length; });
  if (!shown) shown = entries.length;
  document.getElementById('count').textContent = shown
    ? shown + (shown === 1 ? ' order' : ' orders')
    : 'No orders yet';
  applyBoardColumns();
  applySplits();
  writeScrolls();
  fitWallet();
  if (typeof requestAnimationFrame === 'function') requestAnimationFrame(function () {
    applySplits();
    writeScrolls();
    fitWallet();
  });
}

function documentText() {
  var today = document.getElementById('today');
  var dock = document.getElementById('wallet-dock');
  return (today ? today.innerText + '\n\n' : '') + document.getElementById('document').innerText + (dock ? '\n\n' + dock.innerText : '');
}

function ask(message) {
  return chrome.runtime.sendMessage(Object.assign({ source: 'large-order-popup' }, message));
}

document.getElementById('save').addEventListener('click', function () {
  var blob = new Blob([documentText() + '\n'], { type: 'text/plain' });
  var link = document.createElement('a');
  link.href = URL.createObjectURL(blob);
  link.download = 'spoken-orders.txt';
  link.click();
  URL.revokeObjectURL(link.href);
});

document.getElementById('clear').addEventListener('click', function () {
  ask({ type: 'clear-log' }).then(show);
});

document.getElementById('fetch').addEventListener('click', function () {
  var button = document.getElementById('fetch');
  var note = document.getElementById('fetch-note');
  button.disabled = true;
  button.textContent = 'Fetching…';
  if (note) note.textContent = 'Fetching the latest orders…';
  ask({ type: 'fetch-latest' }).then(function (data) {
    show(data);
    var result = data && data.fetch;
    if (note) {
      if (result && result.opened && result.opened.length) {
        note.textContent = 'Opened ' + result.opened.join(', ') + ' to fetch the latest.';
      } else if (result && result.reloaded && result.reloaded.length) {
        note.textContent = 'Reloaded ' + result.reloaded.join(', ') + ' and fetched again.';
      } else if (result && result.fetched && result.fetched.length) {
        note.textContent = 'Fetched ' + result.fetched.join(', ') + '.';
      } else note.textContent = 'Fetch finished.';
    }
  }).catch(function () {
    if (note) note.textContent = 'Fetch failed. Try again.';
  }).then(function () {
    button.disabled = false;
    button.textContent = 'Fetch latest';
    setTimeout(pull, 2000);
    setTimeout(pull, 6000);
  });
});

var latest = null;
function show(data) {
  if (data) latest = data;
  if (latest) render(latest);
}
var accountFlight = null;
var accountNextAt = 0;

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

function readAccount(addressText, force) {
  if (typeof LargeOrderWallet === 'undefined') return Promise.resolve();
  var address = LargeOrderWallet.cleanAddress(addressText);
  if (!address) {
    pageWalletError = String(addressText || '').trim() ? 'Paste a full 0x address' : '';
    if (latest) render(latest);
    return Promise.resolve();
  }
  var now = Date.now();
  if (accountFlight) return accountFlight;
  if (!force && pageWallet && pageWallet.address === address && now < accountNextAt) return Promise.resolve();
  accountNextAt = now + 20000;
  pageWalletError = '';
  var controller = typeof AbortController === 'function' ? new AbortController() : null;
  var timer = controller ? setTimeout(function () { controller.abort(); }, 12000) : null;
  function post(payload) {
    return fetch('https://api.hyperliquid.xyz/info', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
      signal: controller ? controller.signal : undefined
    }).then(function (res) {
      if (!res.ok) throw new Error('http');
      return res.json();
    });
  }
  accountFlight = loadBooks(post, address).then(function (books) {
    if (timer) clearTimeout(timer);
    accountFlight = null;
    if (!books.orders) throw new Error('orders');
    var prior = pageWallet && pageWallet.address === address ? pageWallet : LargeOrderWallet.emptyState();
    prior.address = address;
    pageWallet = LargeOrderWallet.note(prior, books.orders, books.positions, Date.now());
    pageWallet.address = address;
    pageWalletError = '';
    forceWalletPaint = true;
    if (latest) render(latest);
    ask({ type: 'set-wallet', wallet: address }).then(show).catch(function () {});
  }).catch(function () {
    if (timer) clearTimeout(timer);
    accountFlight = null;
    pageWalletError = 'Could not read his orders';
    forceWalletPaint = true;
    if (latest) render(latest);
    ask({ type: 'set-wallet', wallet: address }).then(show).catch(function () {});
  });
  return accountFlight;
}

function pull() {
  ask({ type: 'get' }).then(function (data) {
    show(data);
    var wallet = data && data.wallet;
    var address = (wallet && wallet.address) || (data && data.settings && data.settings.wallet) || '';
    if (!address && keptWalletInput) address = keptWalletInput.value;
    if (address && dockMode === 'book' && !columnHidden.wallet) readAccount(address, false);
    if (dockMode === 'last' && !columnHidden.wallet) ask({ type: 'fetch-symbols', symbols: ['XAU', 'XAG'] }).then(show).catch(function () {});
  }).catch(function () { show(); });
}

function saveWalletField() {
  if (!keptWalletInput) return;
  readAccount(keptWalletInput.value, true);
}
loadSplits();
publishColumns();

function applyBoardColumns() {
  var board = document.querySelector('.board');
  if (!board) return;
  var tracks = PAIRS.map(function (pair) {
    return columnHidden[pair.symbol] ? '46px' : 'minmax(0, 1fr)';
  });
  tracks.push(columnHidden.wallet ? '46px' : 'minmax(0, 1fr)');
  board.style.gridTemplateColumns = tracks.join(' ');
}
loadOrdersOpen();
loadSignalMemory();
syncOrdersButton();
var ordersToggle = document.getElementById('orders-toggle');
if (ordersToggle) {
  ordersToggle.addEventListener('click', function () {
    var open = !anyPaneOpen();
    PAIRS.forEach(function (pair) {
      var key = pair.symbol + ' ' + pair.name;
      if (open) delete paneShut[key];
      else paneShut[key] = true;
      if (open) splitMarks[key] = 70;
    });
    saveSplits();
    saveOrdersOpen();
    syncOrdersButton();
    applySplits();
  });
}
function showCaption(text) {
  var node = document.getElementById('caption');
  if (!node) return;
  var line = String(text || '');
  node.textContent = line;
  if (line) node.removeAttribute('hidden');
  else node.setAttribute('hidden', '');
}
if (chrome.runtime && chrome.runtime.onMessage) {
  chrome.runtime.onMessage.addListener(function (msg) {
    if (!msg || msg.type !== 'caption') return;
    showCaption(msg.text);
  });
}
var zoomTimer = 0;
document.addEventListener('click', function (event) {
  var node = event.target;
  if (!node || !node.closest) return;
  if (node.closest('button, input, textarea, a, .split, .pane-bar, header, #zoom-read')) return;
  var section = node.closest('.box, .call, .top5, .psyche, .advise, .idea, .million-set, .worked, .fact, .chip, .hedge, .hint, .row, .minute-head, .follow-card, .success, .fill');
  if (!section) return;
  var layer = document.getElementById('zoom-read');
  var card = layer && layer.querySelector('.card');
  if (!card) return;
  var copy = section.cloneNode(true);
  copy.querySelectorAll('[style]').forEach(function (child) { child.removeAttribute('style'); });
  copy.removeAttribute('style');
  card.replaceChildren(copy);
  layer.hidden = false;
  layer.classList.add('show');
  clearTimeout(zoomTimer);
  zoomTimer = setTimeout(function () {
    layer.classList.remove('show');
    layer.hidden = true;
  }, 2000);
});
document.addEventListener('pointerdown', function (event) {
  var bar = event.target.closest ? event.target.closest('.split') : null;
  if (!bar) return;
  var column = bar.closest('.column');
  var stats = column && column.querySelector('.stats');
  if (!column || !stats) return;
  splitDrag = {
    key: columnKey(column),
    column: column,
    stats: stats,
    bar: bar,
    startY: event.clientY,
    start: stats.getBoundingClientRect().height
  };
  bar.classList.add('dragging');
  event.preventDefault();
});
document.addEventListener('pointermove', function (event) {
  if (!splitDrag) return;
  var total = splitDrag.column.getBoundingClientRect().height;
  if (!(total > 0)) return;
  var next = splitDrag.start + (event.clientY - splitDrag.startY);
  var pct = Math.min(82, Math.max(18, (next / total) * 100));
  splitMarks[splitDrag.key] = pct;
  splitDrag.stats.style.flex = '0 0 ' + pct + '%';
});
document.addEventListener('pointerup', function () {
  if (!splitDrag) return;
  if (splitDrag.bar) splitDrag.bar.classList.remove('dragging');
  saveSplits();
  splitDrag = null;
});
document.addEventListener('pointercancel', function () {
  if (!splitDrag) return;
  if (splitDrag.bar) splitDrag.bar.classList.remove('dragging');
  saveSplits();
  splitDrag = null;
});
pull();
setInterval(pull, 10000);
setInterval(function () { if (latest && !splitDrag) render(latest); }, 1000);
