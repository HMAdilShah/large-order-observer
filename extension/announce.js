/*
 * Decides which Coinglass orders the extension should speak.
 * The page's own rule: an ended order is Filled when filled USD is at least
 * 90% of the initial size. Otherwise it is Cancelled.
 */
(function (root, factory) {
  var api = factory();
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  root.LargeOrderAnnounce = api;
})(typeof self !== 'undefined' ? self : this, function () {
  var FILLED_FRACTION = 0.9;
  var PRIME_MS = 15000;
  var SKEW_MS = 15000;
  var CALL_USD = 900000;

  function directionCallable(side, bid, ask) {
    if (side !== 'bid' && side !== 'ask') return false;
    var amount = side === 'bid' ? Number(bid) || 0 : Number(ask) || 0;
    return amount > CALL_USD;
  }

  function reconcileOrder(order) {
    if (!order) return order;
    var initial = Number(order.initialUsd);
    var filled = Number(order.filledUsd);
    if (Number.isFinite(initial) && initial >= 0) order.initialUsd = initial;
    if (Number.isFinite(filled) && filled >= 0) order.filledUsd = filled;
    return order;
  }

  function classify(order) {
    if (!order || !(order.initialUsd > 0) || !(order.filledUsd >= 0)) return 'unknown';
    if (order.status === 'filled' || order.status === 'cancelled' ||
        order.status === 'partial' || order.status === 'open') {
      return order.status;
    }
    if (order.endMs == null) return order.filledUsd > 0 ? 'partial' : 'open';
    if (order.filledUsd >= order.initialUsd * FILLED_FRACTION) return 'filled';
    return 'cancelled';
  }

  function fingerprint(order) {
    return [
      order.symbol || '',
      order.side || '',
      Math.round((Number(order.price) || 0) * 100) / 100,
      Math.round(order.initialUsd || 0)
    ].join('|');
  }

  function orderKey(order) {
    if (order.id) return String(order.id);
    return fingerprint(order);
  }

  function identityParts(order) {
    if (!order) return null;
    var symbol = String(order.symbol || '').toUpperCase();
    var text = String(order.text || '');
    var lower = text.toLowerCase();
    if (!symbol) {
      if (lower.indexOf('gold') !== -1) symbol = 'XAU';
      else if (lower.indexOf('silver') !== -1) symbol = 'XAG';
      else if (lower.indexOf('bitcoin') !== -1) symbol = 'BTC';
    }
    var side = order.side;
    if (side !== 'bid' && side !== 'ask') {
      if (lower.indexOf('bid side') !== -1) side = 'bid';
      else if (lower.indexOf('ask side') !== -1) side = 'ask';
    }
    var price = Number(order.price);
    if (!(price > 0)) {
      var priceMatch = lower.match(/price ([0-9]+(?:\.[0-9]+)?)/);
      price = priceMatch ? Number(priceMatch[1]) : 0;
    }
    var initial = Number(order.initialUsd);
    if (!(initial > 0)) initial = spokenDollars(lower, 'initial size');
    if (!(initial > 0)) initial = Number(order.filledUsd) || spokenDollars(lower, 'filled amount');
    if (!symbol || (side !== 'bid' && side !== 'ask') || !(price > 0)) return null;
    return { symbol: symbol, side: side, price: price, initial: initial };
  }

  function pricePartOf(price) {
    return price >= 100 ? Math.round(price) : Math.round(price * 10) / 10;
  }

  function wallKey(order) {
    var parts = identityParts(order);
    if (!parts) return '';
    var sizePart = parts.initial > 0 ? String(Math.round(Math.log(parts.initial) / Math.LN2)) : '0';
    return parts.symbol + '|' + parts.side + '|' + pricePartOf(parts.price) + '|' + sizePart;
  }

  function orderIdentity(order) {
    var parts = identityParts(order);
    if (!parts) return '';
    var exchange = String((order && order.exchange) || '').toLowerCase().replace(/\s+/g, '');
    var initialPart = parts.initial > 0 ? Math.round(parts.initial / 10000) : 0;
    return [parts.symbol, parts.side, exchange, pricePartOf(parts.price), initialPart].join('|');
  }

  function eventKey(order) {
    var identity = orderIdentity(order);
    if (!identity) return '';
    var at = Number(order && order.endMs) > 0 ? Number(order.endMs) : Number(order && order.at) || 0;
    var when = at > 0 ? String(Math.floor(at / 60000)) : String((order && order.endedText) || '').replace(/\s+/g, '');
    return identity + '|' + when;
  }

  function bookKey(order) {
    var parts = identityParts(order);
    if (!parts) return '';
    var exchange = String((order && order.exchange) || '').toLowerCase().replace(/\s+/g, '');
    var pricePart = parts.price >= 100
      ? Math.round(parts.price * 10) / 10
      : Math.round(parts.price * 100) / 100;
    var initialPart = parts.initial > 0 ? Math.round(parts.initial) : 0;
    return [parts.symbol, parts.side, exchange, pricePart, initialPart].join('|');
  }

  function spokenDollars(text, label) {
    var match = String(text || '').match(new RegExp(label + ' ([0-9.]+) (billion|million|thousand) dollars'));
    if (!match) {
      var plain = String(text || '').match(new RegExp(label + ' ([0-9.]+) dollars'));
      return plain ? Number(plain[1]) : 0;
    }
    var n = Number(match[1]);
    if (!Number.isFinite(n)) return 0;
    if (match[2] === 'billion') return n * 1e9;
    if (match[2] === 'million') return n * 1e6;
    return n * 1e3;
  }

  function emptyState() {
    return {
      startedAt: 0,
      firstSnapshotAt: 0,
      primed: false,
      known: {},
      announced: {},
      spoken: {},
      lastReadingAt: 0,
      symbol: '',
      href: '',
      orderCount: 0,
      lastNote: '',
      recent: [],
      counts: { filled: 0, cancelled: 0, partial: 0 }
    };
  }

  function repeatKey(order) {
    var price = Number(order.price) || 0;
    var initial = Number(order.initialUsd) || 0;
    var pricePart = price >= 100 ? Math.round(price) : Math.round(price * 10) / 10;
    var sizePart = Math.round(initial / 50000) * 50000;
    return [
      order.symbol || '',
      order.side || '',
      pricePart,
      sizePart
    ].join('|');
  }

  function alreadySpoken(state, order) {
    if (!state || !state.spoken) return false;
    var event = eventKey(order);
    if (event && state.spoken[event]) return true;
    var key = wallKey(order);
    if (!key || !state.spoken[key]) return false;
    var previous = previousFor(state, order);
    var previousMinute = previous && Number(previous.endMs) > 0 ? Math.floor(Number(previous.endMs) / 60000) : 0;
    var nextMinute = Number(order && order.endMs) > 0 ? Math.floor(Number(order.endMs) / 60000) : 0;
    if (previousMinute && nextMinute && previousMinute !== nextMinute) return false;
    return true;
  }

  function markSpoken(state, order) {
    if (!state.spoken) state.spoken = {};
    var key = wallKey(order);
    if (key) state.spoken[key] = state.spoken[key] || 1;
    var event = eventKey(order);
    if (event) state.spoken[event] = state.spoken[event] || 1;
  }

  function remember(state, order, status) {
    if (status === 'filled' || status === 'cancelled' || status === 'partial') markSpoken(state, order);
    var record = {
      status: status,
      filledUsd: order.filledUsd,
      initialUsd: order.initialUsd,
      endMs: order.endMs == null ? null : order.endMs,
      price: order.price,
      side: order.side,
      exchange: order.exchange,
      market: order.market,
      symbol: order.symbol
    };
    if (order.id) state.known[String(order.id)] = record;
    state.known[fingerprint(order)] = record;
    state.known[repeatKey(order)] = record;
    var keys = Object.keys(state.known);
    if (keys.length > 5000) delete state.known[keys[0]];
  }

  function previousFor(state, order) {
    if (order.id && state.known[String(order.id)]) return state.known[String(order.id)];
    return state.known[repeatKey(order)] || state.known[fingerprint(order)] || state.known[wallKey(order)] || null;
  }

  function amountAtLeast(amount, minimum) {
    var min = Number(minimum);
    if (!Number.isFinite(min) || min <= 0) return true;
    return (Number(amount) || 0) >= min;
  }

  function meetsInitial(order, settings) {
    return amountAtLeast(order.initialUsd, settings.minUsd);
  }

  function meetsFilled(order, settings) {
    return amountAtLeast(order.filledUsd, settings.minFilledUsd);
  }

  function alreadyAnnounced(state, order, kind) {
    var mark = '|' + kind;
    if (order.id && state.announced[String(order.id) + mark]) return true;
    if (state.announced[repeatKey(order) + mark]) return true;
    return !!state.announced[fingerprint(order) + mark];
  }

  function markAnnounced(state, order, kind, now) {
    var mark = '|' + kind;
    if (order.id) state.announced[String(order.id) + mark] = now;
    state.announced[fingerprint(order) + mark] = now;
    state.announced[repeatKey(order) + mark] = now;
    markSpoken(state, order);
  }

  function endedDuringSession(order, state) {
    if (order.endMs == null || !state.startedAt) return false;
    return order.endMs >= state.startedAt - SKEW_MS;
  }

  function endedMinute(value) {
    var ms = Number(value);
    return ms > 0 ? Math.floor(ms / 60000) : 0;
  }

  function bigMetalFill(order, status) {
    var symbol = String(order && order.symbol || '').toUpperCase();
    if (symbol !== 'XAU' && symbol !== 'XAG') return false;
    if (!((Number(order.filledUsd) || 0) >= 1000000)) return false;
    if (status === 'filled') return true;
    return Number(order.endMs) > 0 && status === 'cancelled';
  }

  function decisionFor(order, previous, settings, state) {
    var status = classify(order);
    var fromDom = order.source === 'dom';
    if (bigMetalFill(order, status)) {
      var laterPrint = endedMinute(previous && previous.endMs) && endedMinute(order.endMs) &&
        endedMinute(previous.endMs) !== endedMinute(order.endMs);
      if (alreadySpoken(state, order) && !previous && !laterPrint) return null;
      if (alreadyAnnounced(state, order, 'filled') && !laterPrint) return null;
      var priorUsd = previous ? Number(previous.filledUsd) || 0 : 0;
      var alreadyBig = previous && priorUsd >= 1000000 &&
        (previous.status === 'filled' || (previous.status === 'cancelled' && Number(previous.endMs) > 0));
      if (alreadyBig && !laterPrint) return null;
      if (!previous && order.source !== 'dom' && !(Number(order.endMs) > 0 && endedDuringSession(order, state))) return null;
      return { kind: 'filled', freshDom: false, forceSpeech: true };
    }
    if (!meetsInitial(order, settings)) return null;
    var fillingNow = status === 'filled' && (!previous || previous.status !== 'filled');
    if (alreadySpoken(state, order) && !fillingNow) return null;
    var freshDom = fromDom && !previous;
    var newPrint = endedMinute(previous && previous.endMs) && endedMinute(order.endMs) &&
      endedMinute(previous.endMs) !== endedMinute(order.endMs);
    if (status === 'filled' && settings.announceFilled) {
      if (!meetsFilled(order, settings)) return null;
      if (alreadyAnnounced(state, order, 'filled') && !newPrint) return null;
      var becameFilled = previous && previous.status !== 'filled';
      var grewIntoFilled =
        previous &&
        previous.status === 'filled' &&
        !amountAtLeast(previous.filledUsd, settings.minFilledUsd);
      var arrivedFilled = !fromDom && !previous && endedDuringSession(order, state);
      if (!becameFilled && !grewIntoFilled && !arrivedFilled && !freshDom && !newPrint) return null;
      return { kind: 'filled', freshDom: freshDom && !becameFilled && !arrivedFilled };
    }
    if (status === 'cancelled' && settings.announceCancelled) {
      if (alreadyAnnounced(state, order, 'cancelled') && !newPrint) return null;
      var becameCancelled = previous && previous.status !== 'cancelled' && previous.status !== 'filled';
      var arrivedCancelled = !fromDom && !previous && endedDuringSession(order, state);
      if (!becameCancelled && !arrivedCancelled && !freshDom && !newPrint) return null;
      return { kind: 'cancelled', freshDom: freshDom && !becameCancelled && !arrivedCancelled };
    }
    if (status === 'partial' && settings.announcePartial) {
      if (!meetsFilled(order, settings)) return null;
      if (alreadyAnnounced(state, order, 'partial')) return null;
      if (!previous || !(order.filledUsd > previous.filledUsd)) return null;
      return { kind: 'partial' };
    }
    return null;
  }

  function ingest(state, orders, settings, now) {
    if (!state.startedAt) state.startedAt = now;
    if (!state.firstSnapshotAt && orders.length) state.firstSnapshotAt = now;
    state.orderCount = orders.length;
    state.lastReadingAt = now;
    var alerts = [];
    if (!state.primed) {
      orders.forEach(function (order) {
        reconcileOrder(order);
        remember(state, order, classify(order));
      });
      if (state.firstSnapshotAt && now - state.firstSnapshotAt >= PRIME_MS) {
        state.primed = true;
      }
      return alerts;
    }
    var pending = [];
    orders.forEach(function (order) {
      reconcileOrder(order);
      var previous = previousFor(state, order);
      var decision = decisionFor(order, previous, settings, state);
      var status = classify(order);
      remember(state, order, status);
      if (!decision) {
        noteQuiet(state, order, previous, status, settings);
        return;
      }
      pending.push({ decision: decision, order: order });
    });
    var freshDom = pending.filter(function (item) { return item.decision.freshDom; });
    if (freshDom.length > 3) {
      pending = pending.filter(function (item) {
        if (!item.decision.freshDom) return true;
        return item.order.rowIndex === 0 || item.order.rowIndex === 1;
      });
      if (!pending.some(function (item) { return item.decision.freshDom; })) {
        state.lastNote = 'Several older rows came into view and stayed quiet.';
      }
    }
    pending.forEach(function (item) {
      markAnnounced(state, item.order, item.decision.kind, now);
      if (state.counts[item.decision.kind] != null) state.counts[item.decision.kind] += 1;
      state.lastNote = item.decision.kind === 'cancelled'
        ? 'Announced a cancelled order.'
        : item.decision.kind === 'partial'
          ? 'Announced a partial fill.'
          : 'Announced a filled order.';
      alerts.push({
        kind: item.decision.kind,
        order: item.order,
        at: Number(item.order.endMs) > 0 ? Number(item.order.endMs) : now,
        forceSpeech: !!item.decision.forceSpeech
      });
    });
    return alerts;
  }

  function noteQuiet(state, order, previous, status, settings) {
    if (status !== 'filled' && status !== 'cancelled') return;
    var changed = !previous || previous.status !== status;
    if (!changed) return;
    if (!meetsInitial(order, settings) || (status === 'filled' && !meetsFilled(order, settings))) {
      state.lastNote = 'Saw a ' + status + ' order below your size minimum.';
      return;
    }
    if (order.source === 'dom' && !previous) {
      state.lastNote = 'Saw a ' + status + ' row that was already finished.';
    }
  }

  function parseUsd(raw) {
    var text = String(raw == null ? '' : raw).trim().replace(/,/g, '').replace(/ /g, '');
    if (!text || text === '—' || text === '-' || text === '–') return null;
    text = text.replace(/\$/g, '').replace(/usd/ig, '');
    var multiplier = 1;
    var last = text.charAt(text.length - 1);
    if (last === '亿') {
      multiplier = 100000000;
      text = text.slice(0, -1);
    } else if (last === '万') {
      multiplier = 10000;
      text = text.slice(0, -1);
    } else if (last === 'B' || last === 'b') {
      multiplier = 1000000000;
      text = text.slice(0, -1);
    } else if (last === 'M' || last === 'm') {
      multiplier = 1000000;
      text = text.slice(0, -1);
    } else if (last === 'K' || last === 'k') {
      multiplier = 1000;
      text = text.slice(0, -1);
    }
    var value = Number(text);
    if (!Number.isFinite(value) || value < 0) return null;
    return Math.round(value * multiplier);
  }

  function dateMs(year, month, day, hour, minute, second) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    if (second < 0 || second > 59) return null;
    var date = new Date(year, month - 1, day, hour, minute, second || 0);
    if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) return null;
    var ms = date.getTime();
    return Number.isFinite(ms) ? ms : null;
  }

  function parseEnded(raw, now) {
    var text = String(raw == null ? '' : raw).replace(/\s+/g, ' ').trim();
    if (!text || text === '—' || text === '-' || text === '–') return null;
    var clock = new Date(now || Date.now());
    var year = clock.getFullYear();
    var full = text.match(/^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?$/);
    if (full) {
      return dateMs(Number(full[1]), Number(full[2]), Number(full[3]), Number(full[4] || 0), Number(full[5] || 0), Number(full[6] || 0));
    }
    var short = text.match(/^(\d{1,2})[-/](\d{1,2})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?$/);
    if (!short) return null;
    var month = Number(short[1]);
    var day = Number(short[2]);
    var hour = Number(short[3]);
    var minute = Number(short[4]);
    var second = Number(short[5] || 0);
    var ms = dateMs(year, month, day, hour, minute, second);
    if (ms != null && ms > clock.getTime() + 2 * 24 * 60 * 60 * 1000) {
      ms = dateMs(year - 1, month, day, hour, minute, second);
    }
    return ms;
  }

  function quoteFrom(price, fromText) {
    var match = String(fromText == null ? '' : fromText).replace(/,/g, '').replace(/\s/g, '').match(/(-?\d+(?:\.\d+)?)%/);
    var n = Number(price);
    if (!match || !(n > 0)) return null;
    var factor = 1 + Number(match[1]) / 100;
    if (!(factor > 0)) return null;
    return n / factor;
  }

  function marketPrice(rows) {
    var quotes = [];
    (rows || []).forEach(function (row) {
      var price = Number(row && row.price);
      if (!(price > 0)) price = parsePrice(row && (row.priceText || row.price));
      var quote = quoteFrom(price, row && (row.fromText || row.fromPriceText || ''));
      if (quote > 0) quotes.push(quote);
    });
    if (!quotes.length) return null;
    quotes.sort(function (a, b) { return a - b; });
    return quotes[Math.floor((quotes.length - 1) / 2)];
  }

  function parsePrice(raw) {
    var text = String(raw == null ? '' : raw).trim().replace(/,/g, '').replace(/\$/g, '');
    if (!text || text === '—' || text === '-' || text === '–') return null;
    var value = Number(text);
    if (!Number.isFinite(value) || value <= 0) return null;
    return value;
  }

  function statusFromDomClass(statusClass) {
    var tokens = String(statusClass || '').toLowerCase().split(/\s+/);
    if (tokens.indexOf('filled') !== -1) return 'filled';
    if (tokens.indexOf('cancelled') !== -1 || tokens.indexOf('canceled') !== -1) return 'cancelled';
    for (var i = 0; i < tokens.length; i++) {
      if (tokens[i].indexOf('part') !== -1) return 'partial';
    }
    if (tokens.indexOf('live') !== -1) return 'open';
    return 'unknown';
  }

  function splitVenue(venue) {
    var text = String(venue || '').replace(/\s+/g, ' ').trim();
    var perp = text.match(/^(.*)\s+(perp|perpetual)$/i);
    if (perp) return { exchange: perp[1].trim(), market: 'Perpetual' };
    var spot = text.match(/^(.*)\s+spot$/i);
    if (spot) return { exchange: spot[1].trim(), market: 'Spot' };
    var stripped = text.replace(/\b(bid|ask|buy|sell)\b/ig, '').trim();
    return { exchange: stripped, market: '' };
  }

  function statusFromDomRow(row) {
    var fromClass = statusFromDomClass(row && row.statusClass);
    if (fromClass !== 'unknown') return fromClass;
    var text = String((row && row.statusText) || '').toLowerCase();
    if (text.indexOf('cancel') !== -1) return 'cancelled';
    if (text.indexOf('partial') !== -1) return 'partial';
    if (text.indexOf('fill') !== -1) return 'filled';
    if (text.indexOf('open') !== -1 || text.indexOf('live') !== -1) return 'open';
    return 'unknown';
  }

  function domOrders(rows, symbol, now) {
    var orders = [];
    (rows || []).forEach(function (row) {
      var side = row.side === 'bid' || row.side === 'ask' ? row.side : 'unknown';
      if (side === 'unknown') return;
      var price = parsePrice(row.priceText);
      var initialUsd = parseUsd(row.initialText);
      var filledUsd = parseUsd(row.filledText);
      var remainingUsd = parseUsd(row.remainingText);
      if (!(filledUsd > 0) && initialUsd != null && remainingUsd != null && initialUsd > remainingUsd) {
        filledUsd = initialUsd - remainingUsd;
      }
      if (filledUsd == null) filledUsd = 0;
      if (price == null || initialUsd == null) return;
      var amounts = reconcileOrder({ initialUsd: initialUsd, filledUsd: filledUsd });
      var endedText = row.endedText || '';
      var endMs = parseEnded(endedText, now);
      var status = statusFromDomRow(row);
      if (status === 'unknown') {
        if (endMs) status = amounts.filledUsd >= amounts.initialUsd * FILLED_FRACTION ? 'filled' : 'cancelled';
        else if (amounts.filledUsd > 0) status = 'partial';
        else return;
      }
      var venue = splitVenue(row.venue);
      orders.push({
        id: '',
        symbol: symbol || '',
        exchange: venue.exchange || 'Book',
        market: venue.market,
        side: side,
        price: price,
        initialUsd: amounts.initialUsd,
        filledUsd: amounts.filledUsd,
        status: status,
        source: 'dom',
        rowIndex: row.rowIndex,
        endedText: endedText,
        endMs: endMs
      });
    });
    return orders;
  }

  function pickFemaleVoice(voices) {
    var ranked = [
      'samantha (premium)',
      'samantha (enhanced)',
      'samantha',
      'karen',
      'moira',
      'victoria',
      'tessa',
      'allison',
      'ava',
      'susan',
      'zira',
      'aria',
      'jenny',
      'google us english'
    ];
    function voiceName(voice) {
      return String((voice && (voice.voiceName || voice.name)) || '');
    }
    function isFemale(voice) {
      var name = voiceName(voice).toLowerCase();
      var lang = String((voice && voice.lang) || '').toLowerCase().replace('_', '-');
      if (lang && lang.indexOf('en') !== 0) return false;
      if (/male/.test(name) && !/female/.test(name)) return false;
      var gender = String((voice && voice.gender) || '').toLowerCase();
      if (gender === 'female') return true;
      if (/samantha|karen|moira|victoria|tessa|allison|ava|susan|zira|aria|jenny|female/.test(name)) return true;
      if (name.indexOf('google us english') === 0) return true;
      return false;
    }
    var female = (voices || []).filter(isFemale);
    var i;
    var j;
    for (i = 0; i < ranked.length; i++) {
      for (j = 0; j < female.length; j++) {
        var name = voiceName(female[j]).toLowerCase();
        if (name === ranked[i] || name.indexOf(ranked[i]) === 0) return voiceName(female[j]);
      }
    }
    for (j = 0; j < female.length; j++) {
      if (/premium|enhanced|neural|natural/.test(voiceName(female[j]).toLowerCase())) {
        return voiceName(female[j]);
      }
    }
    return female.length ? voiceName(female[0]) : '';
  }

  function symbolName(symbol) {
    var names = { XAU: 'gold', XAG: 'silver', BTC: 'bitcoin', ETH: 'ethereum', SOL: 'solana' };
    return names[symbol] || symbol || 'the market';
  }

  function speakUsd(amount) {
    var n = Number(amount);
    if (!Number.isFinite(n) || n <= 0) return '0 dollars';
    if (n >= 1e9) return (Math.round(n / 1e8) / 10) + ' billion dollars';
    if (n >= 1e6) return (Math.round(n / 1e5) / 10) + ' million dollars';
    if (n >= 1e3) return Math.round(n / 1e3) + ' thousand dollars';
    return Math.round(n) + ' dollars';
  }

  function speakPrice(price) {
    var n = Number(price);
    if (!Number.isFinite(n)) return 'unknown';
    if (n >= 100) return String(Math.round(n));
    return String(Math.round(n * 100) / 100);
  }

  function sidePhrase(side) {
    if (side === 'bid') return 'Bid side';
    if (side === 'ask') return 'Ask side';
    return 'Unknown side';
  }

  function venuePhrase(order) {
    var name = (order.exchange || 'Unknown exchange').trim();
    var market = (order.market || '').toLowerCase();
    if (market === 'perpetual' || market === 'perp') return name + ' Perpetual';
    if (market === 'spot') return name + ' Spot';
    return order.market ? name + ' ' + order.market : name;
  }

  function entrySide(entry) {
    if (!entry) return '';
    if (entry.side === 'bid' || entry.side === 'ask') return entry.side;
    var text = String(entry.text || '').toLowerCase();
    if (text.indexOf('bid side') !== -1) return 'bid';
    if (text.indexOf('ask side') !== -1) return 'ask';
    return '';
  }

  function orderSize(order) {
    return Math.max(Number(order && order.initialUsd) || 0, Number(order && order.filledUsd) || 0);
  }

  function opinion(options) {
    var now = options && options.now ? options.now : Date.now();
    var entries = (options && options.entries) || [];
    var windows = [
      { ms: 5 * 60 * 1000, weight: 8 },
      { ms: 10 * 60 * 1000, weight: 6 },
      { ms: 15 * 60 * 1000, weight: 4 },
      { ms: 30 * 60 * 1000, weight: 2 },
      { ms: 60 * 60 * 1000, weight: 1 }
    ];
    var buyer = 0;
    var seller = 0;
    windows.forEach(function (span) {
      entries.forEach(function (entry) {
        if (!(Number(entry.at) >= now - span.ms)) return;
        if (entry.kind && entry.kind !== 'filled' && entry.kind !== 'partial' && entry.kind !== 'cancelled' && entry.kind !== 'open') return;
        var amount = executedUsd(entry);
        if (!(amount > 0)) return;
        var side = entrySide(entry);
        if (side === 'bid') buyer += amount * span.weight;
        else if (side === 'ask') seller += amount * span.weight;
      });
    });
    var order = options && options.order;
    var size = orderSize(order);
    if (order && size > 1000000) {
      if (order.side === 'bid') buyer += size * 3;
      else if (order.side === 'ask') seller += size * 3;
    }
    var direction = 'balanced';
    var cls = '';
    if (buyer > seller * 1.15 && buyer > 0) {
      direction = 'bullish';
      cls = 'long';
    } else if (seller > buyer * 1.15 && seller > 0) {
      direction = 'bearish';
      cls = 'short';
    }
    var text = direction === 'bullish'
      ? 'Bullish. Buyers are stronger.'
      : direction === 'bearish'
        ? 'Bearish. Sellers are stronger.'
        : 'Balanced. Neither side is clearly stronger.';
    return {
      direction: direction,
      cls: cls,
      buyer: buyer,
      seller: seller,
      text: text,
      detail: 'The last 5 minutes count most, then 10 minutes, 30 minutes, and 1 hour.'
    };
  }

  function shortSize(amount) {
    var n = Number(amount) || 0;
    if (n >= 1e9) {
      var billions = Math.round(n / 1e8) / 10;
      return (billions % 1 === 0 ? String(Math.round(billions)) : String(billions)) + ' billion';
    }
    if (n >= 1e6) {
      var millions = Math.round(n / 1e5) / 10;
      return (millions % 1 === 0 ? String(Math.round(millions)) : String(millions)) + ' million';
    }
    if (n >= 1e3) return Math.round(n / 1e3) + ' thousand';
    return Math.round(n) + ' dollars';
  }

  function clockPhrase(at) {
    if (!(Number(at) > 0)) return '';
    var date = new Date(Number(at));
    var hour = date.getHours();
    var minute = date.getMinutes();
    return (hour < 10 ? '0' : '') + hour + ':' + (minute < 10 ? '0' : '') + minute;
  }

  function readyLine(order, view) {
    if (!(orderSize(order) > 1000000)) return '';
    var direction = view && (view.direction === 'bullish' || view.direction === 'bearish')
      ? view.direction
      : (order.side === 'ask' ? 'bearish' : 'bullish');
    var pair = String((order && order.symbol) || 'market').toLowerCase();
    var side = order && order.side === 'ask' ? 'sell' : 'buy';
    var when = clockPhrase(view && view.at);
    var level = Number(order && order.price) > 0 ? speakPrice(order.price) : '';
    return pair + ' ' + shortSize(orderSize(order)) + ' ' + side + ', ' + direction + (when ? ', ' + when : '') + (level ? ', ' + level : '');
  }

  function directionSpeech(change) {
    var pair = String((change && change.symbol) || 'market').toLowerCase();
    var next = change && change.next;
    var direction = next === 'ask' ? 'bearish' : next === 'bid' ? 'bullish' : 'neutral';
    var when = clockPhrase(change && change.at);
    var level = Number(change && change.price) > 0 ? speakPrice(change.price) : '';
    var buyers = Number(change && change.bid) > 0 ? shortSize(change.bid) : '0';
    var sellers = Number(change && change.ask) > 0 ? shortSize(change.ask) : '0';
    return pair + ' ' + direction + (when ? ' ' + when : '') + (level ? ', ' + level : '') + ', buy ' + buyers + ', sell ' + sellers;
  }

  function speechText(alert) {
    var order = alert.order;
    var name = symbolName(order.symbol);
    var lead = alert.kind === 'cancelled'
      ? name + ' order cancelled.'
      : alert.kind === 'partial'
        ? 'Partial fill. ' + name + '.'
        : name + ' order filled.';
    return lead + ' ' + venuePhrase(order) + '. ' + sidePhrase(order.side) +
      '. Price ' + speakPrice(order.price) +
      '. Initial size ' + speakUsd(order.initialUsd) +
      '. Filled amount ' + speakUsd(order.filledUsd) + '.';
  }

  function kindLabel(kind) {
    if (kind === 'cancelled') return 'Cancelled';
    if (kind === 'partial') return 'Partial';
    if (kind === 'test') return 'Test';
    if (kind === 'summary') return 'More';
    return 'Filled';
  }

  function transcriptDocument(entries, formatWhen) {
    var list = (entries || []).slice().sort(function (a, b) {
      return (a.at || 0) - (b.at || 0);
    });
    return list.map(function (entry) {
      var when = formatWhen ? formatWhen(entry.at) : String(entry.at || '');
      var heading = [when, entry.symbol || '', kindLabel(entry.kind)].filter(function (part) {
        return part;
      }).join('  ');
      return heading + '\n' + (entry.text || '');
    }).join('\n\n');
  }

  function executedUsd(entry) {
    var amount = Number(entry && entry.filledUsd) || 0;
    if (amount > 0) return amount;
    return spokenDollars(entry && entry.text, 'filled amount');
  }

  function countsInStrength(entry) {
    if (!entry || entry.kind === 'test' || entry.kind === 'summary') return false;
    if (!(executedUsd(entry) > 0)) return false;
    return !entry.kind || entry.kind === 'filled' || entry.kind === 'partial' || entry.kind === 'cancelled' || entry.kind === 'open';
  }

  function sideOfAmounts(bid, ask) {
    if (!(bid > 0) && !(ask > 0)) return '';
    if (bid === ask) return 'neutral';
    return bid > ask ? 'bid' : 'ask';
  }

  function uniqueFills(entries) {
    var best = {};
    var order = [];
    (entries || []).forEach(function (entry) {
      var mark = bookKey(entry);
      var at = Number(entry && entry.at) || 0;
      var key = mark ? mark + '|' + (at > 0 ? Math.floor(at / 60000) : '') : '';
      if (!key) key = [entry && entry.symbol, entry && entry.side, entry && entry.price, entry && entry.at, entry && entry.kind, entry && entry.text].join('|');
      var prior = best[key];
      if (!prior) {
        best[key] = entry;
        order.push(key);
        return;
      }
      var nextAmount = executedUsd(entry);
      var priorAmount = executedUsd(prior);
      if (nextAmount > priorAmount || (at > (Number(prior.at) || 0) && nextAmount >= priorAmount)) best[key] = entry;
    });
    return order.map(function (key) { return best[key]; });
  }

  function windowBook(entries, now, ms) {
    var clock = now || Date.now();
    var bid = 0;
    var ask = 0;
    uniqueFills(entries).forEach(function (entry) {
      if (ms && !(Number(entry.at) >= clock - ms)) return;
      if (!countsInStrength(entry)) return;
      var side = entrySide(entry);
      var amount = executedUsd(entry);
      if (side === 'bid') bid += amount;
      else if (side === 'ask') ask += amount;
    });
    return { bid: bid, ask: ask };
  }

  function frameDirections(entries, now) {
    var clock = now || Date.now();
    var rows = uniqueFills(entries);
    function totals(ms) {
      var bid = 0;
      var ask = 0;
      rows.forEach(function (entry) {
        if (ms && !(Number(entry.at) >= clock - ms)) return;
        if (!countsInStrength(entry)) return;
        var side = entrySide(entry);
        var amount = executedUsd(entry);
        if (side === 'bid') bid += amount;
        else if (side === 'ask') ask += amount;
      });
      return sideOfAmounts(bid, ask);
    }
    var spans = [
      { key: '5m', ms: 5 * 60 * 1000 },
      { key: '10m', ms: 10 * 60 * 1000 },
      { key: '15m', ms: 15 * 60 * 1000 },
      { key: '30m', ms: 30 * 60 * 1000 },
      { key: '1h', ms: 60 * 60 * 1000 },
      { key: '2h', ms: 2 * 60 * 60 * 1000 },
      { key: '4h', ms: 4 * 60 * 60 * 1000 },
      { key: '12h', ms: 12 * 60 * 60 * 1000 },
      { key: '24h', ms: 24 * 60 * 60 * 1000 }
    ];
    var frames = {};
    spans.forEach(function (span) { frames[span.key] = totals(span.ms); });
    frames.current = frames['5m'] || '';
    return frames;
  }

  function frameDollars(frame) {
    return {
      bid: Number(frame && frame.bid) || 0,
      ask: Number(frame && frame.ask) || 0
    };
  }

  function weightedSide(frames, keys) {
    var value = 0;
    (keys || []).forEach(function (key, index) {
      var money = frameDollars(frames[key]);
      var total = money.bid + money.ask;
      if (!(total > 0) || money.bid === money.ask) return;
      var tilt = (money.bid - money.ask) / total;
      value += tilt * (index + 1) * Math.log10(total + 10);
    });
    return value;
  }

  function leadingFrames(frames, keys, side) {
    var rows = [];
    (keys || []).forEach(function (key) {
      var money = frameDollars(frames[key]);
      if (side === 'bid' && money.bid > money.ask) rows.push({ key: key, usd: money.bid });
      if (side === 'ask' && money.ask > money.bid) rows.push({ key: key, usd: money.ask });
    });
    rows.sort(function (a, b) { return b.usd - a.usd; });
    return rows.map(function (row) { return row.key; });
  }

  function clearSide(bid, ask) {
    bid = Number(bid) || 0;
    ask = Number(ask) || 0;
    if (bid > ask * 1.15) return 'bid';
    if (ask > bid * 1.15) return 'ask';
    return '';
  }

  function nestedPrior(host, fresh) {
    if (host.bid >= fresh.bid && host.ask >= fresh.ask) {
      return { bid: host.bid - fresh.bid, ask: host.ask - fresh.ask };
    }
    return { bid: host.bid, ask: host.ask };
  }

  function intoWall(price, priceDir, plan) {
    var level = Number(price) || 0;
    if (!(level > 0) || !plan) return '';
    var support = Number(plan.support) || 0;
    var resistance = Number(plan.resistance) || 0;
    if (priceDir === 'up' && resistance > level && (resistance - level) / level <= 0.004) return 'ask';
    if (priceDir === 'down' && support > 0 && support < level && (level - support) / level <= 0.004) return 'bid';
    return '';
  }

  function psyche(input) {
    var frames = input && input.frames || {};
    var priceDir = input && input.priceDir === 'up' ? 'up' : input && input.priceDir === 'down' ? 'down' : '';
    var freshKey = frames['15m'] ? '15m' : frames['10m'] ? '10m' : '5m';
    var fresh = frameDollars(frames[freshKey]);
    var longerKeys = ['24h', '12h', '4h', '2h', '1h', '30m'];
    var hostKey = '';
    var host = { bid: 0, ask: 0 };
    longerKeys.forEach(function (key) {
      if (hostKey) return;
      var money = frameDollars(frames[key]);
      if (money.bid + money.ask > 0) {
        hostKey = key;
        host = money;
      }
    });
    var prior = hostKey ? nestedPrior(host, fresh) : { bid: 0, ask: 0 };
    var priorSide = clearSide(prior.bid, prior.ask);
    var invite = priceDir === 'up' ? 'bid' : priceDir === 'down' ? 'ask' : clearSide(fresh.bid, fresh.ask);
    var wallFade = intoWall(input && input.price, priceDir, input && input.plan);
    var trap = false;
    var side = '';
    if (invite === 'bid' && (priorSide === 'ask' || wallFade === 'ask')) {
      trap = true;
      side = 'ask';
    } else if (invite === 'ask' && (priorSide === 'bid' || wallFade === 'bid')) {
      trap = true;
      side = 'bid';
    } else if (invite && priorSide === invite) {
      side = invite;
    }
    var mood = invite === 'bid' ? 'bullish' : invite === 'ask' ? 'bearish' : '';
    var priceLine = priceDir === 'up' ? 'Price is rising. ' : priceDir === 'down' ? 'Price is falling. ' : '';
    var leaders = leadingFrames(frames, longerKeys, side);
    if (!mood && !side) {
      return {
        line: 'No psychological invitation yet.',
        signal: 'Wait. The stats have no side.',
        trap: false,
        side: '',
        invite: '',
        priceDir: priceDir,
        leaders: []
      };
    }
    var line = priceLine + (mood ? mood.charAt(0).toUpperCase() + mood.slice(1) + '.' : 'No fresh invitation.');
    var signal = 'Wait. Stats do not confirm.';
    if (trap && side === 'ask') signal = 'Sell or wait. Trap.';
    else if (trap && side === 'bid') signal = 'Buy or wait. Trap.';
    else if (side === 'bid') signal = 'Stay with the buy.';
    else if (side === 'ask') signal = 'Stay with the sell.';
    return {
      line: line.trim(),
      signal: signal,
      trap: trap,
      side: side,
      invite: invite,
      priceDir: priceDir,
      leaders: leaders
    };
  }

  function advise(input) {
    var mind = psyche(input || {});
    var priceBit = mind.priceDir === 'up' ? 'Price is rising. ' : mind.priceDir === 'down' ? 'Price is falling. ' : '';
    var lead = '';
    if (mind.leaders.length) {
      lead = mind.leaders.slice(0, 3).join(', ') + (mind.side === 'ask' ? ' sellers are heavier. ' : ' buyers are heavier. ');
    }
    var action = mind.side === 'ask'
      ? 'Sell or wait.'
      : mind.side === 'bid'
        ? 'Buy or wait.'
        : 'Wait. Windows are split.';
    var plan = input && input.plan;
    function wallAt(level) {
      var n = Number(level);
      if (!(n > 0)) return '';
      var text = n.toFixed(n >= 100 ? 1 : 2);
      var parts = text.split('.');
      parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
      return parts.join('.');
    }
    var where = '';
    if (plan && mind.side === 'bid' && Number(plan.support) > 0) where = ' Bid wall at ' + wallAt(plan.support) + '.';
    if (plan && mind.side === 'ask' && Number(plan.resistance) > 0) where = ' Ask wall at ' + wallAt(plan.resistance) + '.';
    return {
      side: mind.side,
      trap: mind.trap,
      line: (priceBit + lead + action + where).trim()
    };
  }

  function tradeIdea(symbol, entries, now, marketPrice) {
    var pair = String(symbol || '').toUpperCase();
    var width = pair === 'BTC' ? 50 : pair === 'XAU' ? 1 : pair === 'XAG' ? 0.05 : 1;
    var clock = now || Date.now();
    var span = 4 * 60 * 60 * 1000;
    var bids = {};
    var asks = {};
    var lastPrice = 0;
    (entries || []).forEach(function (entry) {
      if (!(Number(entry.at) >= clock - span)) return;
      if (!countsInStrength(entry)) return;
      var levelPrice = Number(entry.price);
      if (!(levelPrice > 0)) return;
      lastPrice = levelPrice;
      var bucket = Math.round(levelPrice / width) * width;
      var amount = executedUsd(entry);
      var side = entrySide(entry);
      if (side === 'bid') bids[bucket] = (bids[bucket] || 0) + amount;
      else if (side === 'ask') asks[bucket] = (asks[bucket] || 0) + amount;
    });
    var price = Number(marketPrice) > 0 ? Number(marketPrice) : lastPrice;
    if (!(price > 0)) return null;
    function walls(map, below) {
      var rows = [];
      Object.keys(map).forEach(function (key) {
        var level = Number(key);
        var amount = map[key];
        if (!(amount > 0) || Math.abs(level - price) / price > 0.02) return;
        if (below && !(level < price)) return;
        if (!below && !(level > price)) return;
        rows.push({ level: level, amount: amount, distance: Math.abs(level - price) });
      });
      return rows;
    }
    function pick(rows) {
      if (!rows.length) return null;
      var heavy = rows[0];
      var near = rows[0];
      rows.forEach(function (row) {
        if (row.amount > heavy.amount) heavy = row;
        if (row.distance < near.distance) near = row;
      });
      if (near.level !== heavy.level && near.amount >= heavy.amount * 0.7) return near;
      return heavy;
    }
    var support = pick(walls(bids, true));
    var resistance = pick(walls(asks, false));
    var bidAll = 0;
    var askAll = 0;
    walls(bids, true).forEach(function (row) { bidAll += row.amount; });
    walls(asks, false).forEach(function (row) { askAll += row.amount; });
    var bias = bidAll === askAll ? '' : bidAll > askAll ? 'bid' : 'ask';
    if (!bias) return null;
    var defend = bias === 'bid' ? support : resistance;
    if (!defend) return null;
    var target = bias === 'bid' ? resistance : support;
    var half = width / 2;
    var low = defend.level - half;
    var high = defend.level + half;
    return {
      bias: bias,
      support: support ? support.level : 0,
      supportUsd: support ? support.amount : 0,
      resistance: resistance ? resistance.level : 0,
      resistanceUsd: resistance ? resistance.amount : 0,
      bidUsd: bidAll,
      askUsd: askAll,
      correctLow: low,
      correctHigh: high,
      tp: target ? target.level : 0,
      tpRole: target ? (bias === 'bid' ? 'ask wall' : 'bid wall') : '',
      sl: bias === 'bid' ? low - width : high + width,
      slRole: bias === 'bid' ? 'under support' : 'above resistance'
    };
  }

  function fillKind(order) {
    var kind = order.status || classify(order);
    if (kind !== 'filled' && kind !== 'cancelled' && kind !== 'partial') kind = 'partial';
    return kind;
  }

  function minuteOf(ms) {
    var n = Number(ms) || 0;
    return n > 0 ? Math.floor(n / 60000) : 0;
  }

  function rowKey(entry) {
    if (!entry) return '';
    if (entry.bookKey) return entry.bookKey;
    var key = bookKey(entry);
    if (key) entry.bookKey = key;
    return key;
  }

  function makeFill(order, amount, at, kind, key, live) {
    var entry = {
      at: at,
      kind: kind,
      symbol: order.symbol || '',
      side: order.side || '',
      exchange: order.exchange || '',
      price: order.price,
      initialUsd: order.initialUsd,
      filledUsd: amount,
      text: '',
      bookKey: key
    };
    if (live) entry.live = true;
    return entry;
  }

  function syncFills(entries, orders, now) {
    var list = entries || [];
    var clock = now || Date.now();
    function rowsFor(key) {
      var rows = [];
      for (var i = 0; i < list.length; i++) {
        if (rowKey(list[i]) === key) rows.push(list[i]);
      }
      return rows;
    }
    function sumRows(rows) {
      var total = 0;
      for (var i = 0; i < rows.length; i++) total += Number(rows[i].filledUsd) || 0;
      return total;
    }
    function trimEachSymbol() {
      var grouped = {};
      for (var i = 0; i < list.length; i++) {
        var symbol = list[i].symbol || '';
        if (!grouped[symbol]) grouped[symbol] = [];
        grouped[symbol].push(i);
      }
      var drop = {};
      Object.keys(grouped).forEach(function (symbol) {
        var indexes = grouped[symbol];
        if (indexes.length <= 1600) return;
        indexes.sort(function (a, b) { return (Number(list[a].at) || 0) - (Number(list[b].at) || 0); });
        for (var n = 0; n < indexes.length - 1600; n++) drop[indexes[n]] = true;
      });
      var kept = [];
      for (var k = 0; k < list.length; k++) if (!drop[k]) kept.push(list[k]);
      if (kept.length === list.length) return;
      list.length = 0;
      for (var j = 0; j < kept.length; j++) list.push(kept[j]);
    }
    (orders || []).forEach(function (order) {
      var filled = Number(order.filledUsd) || 0;
      if (!(filled > 0)) return;
      var key = bookKey(order);
      if (!key) return;
      var endMs = Number(order.endMs) > 0 ? Number(order.endMs) : 0;
      var kind = fillKind(order);
      var rows = rowsFor(key);
      var liveRows = [];
      var exact = null;
      var endMinute = minuteOf(endMs);
      for (var r = 0; r < rows.length; r++) {
        if (rows[r].live) liveRows.push(rows[r]);
        else if (endMinute && minuteOf(rows[r].at) === endMinute) exact = rows[r];
      }
      if (endMs) {
        if (exact) {
          if (filled > (Number(exact.filledUsd) || 0)) exact.filledUsd = filled;
          exact.at = endMs;
          exact.kind = kind;
          exact.bookKey = key;
          return;
        }
        if (liveRows.length) {
          var liveSum = sumRows(liveRows);
          for (var i = 0; i < liveRows.length; i++) {
            liveRows[i].live = false;
            liveRows[i].kind = kind;
          }
          if (filled > liveSum) list.push(makeFill(order, filled - liveSum, endMs, kind, key, false));
          return;
        }
        list.push(makeFill(order, filled, endMs, kind, key, false));
        return;
      }
      var liveSum = sumRows(liveRows);
      if (!liveRows.length) {
        var seen = false;
        for (var s = 0; s < rows.length; s++) {
          if (rows[s].live) continue;
          if (minuteOf(rows[s].at) === minuteOf(clock) && (Number(rows[s].filledUsd) || 0) >= filled) seen = true;
        }
        if (seen) return;
        var born = Number(order.startMs) > 0 ? Number(order.startMs) : clock;
        list.push(makeFill(order, filled, born, 'partial', key, true));
        return;
      }
      if (!(filled > liveSum)) return;
      var delta = filled - liveSum;
      var slice = null;
      for (var j = 0; j < liveRows.length; j++) {
        if (minuteOf(liveRows[j].at) === minuteOf(clock)) slice = liveRows[j];
      }
      if (slice) {
        slice.filledUsd = (Number(slice.filledUsd) || 0) + delta;
        return;
      }
      list.push(makeFill(order, delta, clock, 'partial', key, true));
    });
    trimEachSymbol();
    return list;
  }

  function noteText(alert) {
    var order = alert.order;
    var title = alert.kind === 'cancelled'
      ? 'Order cancelled'
      : alert.kind === 'partial'
        ? 'Partial fill'
        : 'Order filled';
    return {
      title: title + ' · ' + (order.symbol || ''),
      body: sidePhrase(order.side) + ' · ' + venuePhrase(order) +
        '\nPrice ' + speakPrice(order.price) +
        ' · Filled ' + speakUsd(order.filledUsd)
    };
  }

  return {
    classify: classify,
    orderKey: orderKey,
    emptyState: emptyState,
    ingest: ingest,
    reconcileOrder: reconcileOrder,
    repeatKey: repeatKey,
    wallKey: wallKey,
    eventKey: eventKey,
    bookKey: bookKey,
    frameDirections: frameDirections,
    psyche: psyche,
    advise: advise,
    tradeIdea: tradeIdea,
    windowBook: windowBook,
    orderIdentity: orderIdentity,
    speechText: speechText,
    opinion: opinion,
    clockPhrase: clockPhrase,
    readyLine: readyLine,
    shortSize: shortSize,
    directionCallable: directionCallable,
    directionSpeech: directionSpeech,
    noteText: noteText,
    transcriptDocument: transcriptDocument,
    parseUsd: parseUsd,
    parseEnded: parseEnded,
    parsePrice: parsePrice,
    quoteFrom: quoteFrom,
    marketPrice: marketPrice,
    domOrders: domOrders,
    syncFills: syncFills,
    pickFemaleVoice: pickFemaleVoice,
    PRIME_MS: PRIME_MS
  };
});
