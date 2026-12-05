/*
 * In-page observer for the Coinglass large-order page.
 * Wraps JSON.parse after the page decrypts its own book. Filled versus
 * cancelled is decided in the extension, not here.
 */
(function (factory) {
  var api = factory();
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  if (typeof window !== 'undefined' && window.document) api.install();
})(function () {
  var EXCHANGES = {
    '6': 'Binance',
    '138': 'OKX',
    '116': 'Bybit',
    '34': 'Coinbase',
    '146': 'Hyperliquid',
    '112': 'Bitget',
    '19': 'Gate',
    '151': 'Aster',
    '32': 'Bitfinex',
    '25': 'Bitstamp',
    '145': 'Crypto.com',
    '24': 'Gemini',
    '122': 'Kraken',
    '149': 'Upbit'
  };

  function finiteNumber(value) {
    var n = typeof value === 'number' ? value : Number(value);
    return Number.isFinite(n) ? n : null;
  }

  function toMillis(value) {
    if (value == null || value === '') return null;
    var n = finiteNumber(value);
    if (n == null || n <= 0) return null;
    if (n < 1e12) return Math.round(n * 1000);
    return Math.round(n);
  }

  function sideOf(value) {
    var n = finiteNumber(value);
    if (n === 2 || value === 'bid' || value === 'buy') return 'bid';
    if (n === 1 || value === 'ask' || value === 'sell') return 'ask';
    return 'unknown';
  }

  function venueFromInstrument(name, exName) {
    var parts = String(name == null ? '' : name).split(':');
    var id = parts[0] || '';
    var perp = parts.length > 3 && parts[3] === '1';
    var exchange = EXCHANGES[id] || (exName ? String(exName) : (id ? 'Exchange ' + id : ''));
    return {
      exchange: exchange,
      market: perp ? 'Perpetual' : 'Spot',
      venueKey: (id || 'x') + (perp ? '-perp' : '-spot')
    };
  }

  function looksLikeOrder(row) {
    return !!row && typeof row === 'object' &&
      ('startUsd' in row || 'volUsd' in row) &&
      ('price' in row) &&
      ('side' in row);
  }

  function normalizeRow(row, venue) {
    if (!looksLikeOrder(row)) return null;
    var price = finiteNumber(row.price);
    var initialUsd = finiteNumber(row.startUsd);
    var filledUsd = finiteNumber(row.volUsd);
    if (price == null || price <= 0) return null;
    if (initialUsd == null || initialUsd < 0) return null;
    if (filledUsd == null || filledUsd < 0) return null;
    var idPart = row.id == null ? '' : String(row.id);
    return {
      id: idPart ? (venue.venueKey + '/' + idPart) : '',
      exchange: venue.exchange,
      market: venue.market,
      side: sideOf(row.side),
      price: price,
      initialUsd: initialUsd,
      filledUsd: filledUsd,
      startMs: toMillis(row.startTime),
      endMs: toMillis(row.endTime),
      snapMs: toMillis(row.currentTime)
    };
  }

  function orderBlocks(value) {
    if (Array.isArray(value)) return value;
    if (value && typeof value === 'object' && Array.isArray(value.data)) return value.data;
    return null;
  }

  function extractOrders(value) {
    var blocks = orderBlocks(value);
    if (!blocks) return null;
    var orders = [];
    var recognized = false;
    for (var i = 0; i < blocks.length; i++) {
      var block = blocks[i];
      if (!block || !block.instrument || !Array.isArray(block.list)) continue;
      var sample = null;
      for (var s = 0; s < block.list.length; s++) {
        if (looksLikeOrder(block.list[s])) { sample = block.list[s]; break; }
      }
      if (!sample) continue;
      recognized = true;
      var venue = venueFromInstrument(block.instrument.name, block.instrument.exName);
      if (!venue.exchange) continue;
      for (var j = 0; j < block.list.length; j++) {
        var order = normalizeRow(block.list[j], venue);
        if (order) orders.push(order);
      }
    }
    return recognized ? orders : null;
  }

  function textOf(root, selector) {
    if (!root) return '';
    var el = root.querySelector(selector);
    return el ? (el.textContent || '').trim() : '';
  }

  function cellMoney(cell) {
    if (!cell) return '';
    return (cell.textContent || '').replace(/\s+/g, ' ').trim();
  }

  function firstText(cell) {
    if (!cell) return '';
    for (var n = cell.firstChild; n; n = n.nextSibling) {
      if (n.nodeType === 3 && (n.nodeValue || '').trim()) return n.nodeValue.trim();
    }
    return (cell.textContent || '').replace(/\s+/g, ' ').trim();
  }

  function headerMap(table) {
    var heads = table.querySelectorAll('thead th, thead td');
    if (!heads.length && table.parentElement) {
      heads = table.parentElement.querySelectorAll('th');
    }
    var map = {};
    for (var i = 0; i < heads.length; i++) {
      var label = (heads[i].textContent || '').replace(/\s+/g, ' ').trim().toLowerCase();
      if (!label) continue;
      if (label.indexOf('filled') !== -1 && label.indexOf('fill') !== -1) map.filled = i;
      else if (label.indexOf('initial') !== -1) map.initial = i;
      else if (label.indexOf('remaining') !== -1) map.remaining = i;
      else if (label.indexOf('from price') !== -1) map.fromPrice = i;
      else if (label === 'price' || label.indexOf('price') === 0) map.price = i;
      else if (label.indexOf('ended') !== -1 || label === 'end') map.ended = i;
      else if (label.indexOf('status') !== -1) map.status = i;
    }
    return map;
  }

  function cellAt(tr, index) {
    if (index == null) return null;
    return tr.children[index] || null;
  }

  function readRow(tr, columns) {
    if (!tr || tr.classList.contains('lo-pad') || tr.classList.contains('bdiv')) return null;
    var sideEl = tr.querySelector('td.vn b, b.bid, b.ask');
    var sideClass = sideEl ? String(sideEl.className || '') : '';
    var side = /\bbid\b/.test(sideClass) ? 'bid' : (/\bask\b/.test(sideClass) ? 'ask' : 'unknown');
    var venueCell = tr.querySelector('td.vn') || tr.children[0];
    if (side === 'unknown' && venueCell) {
      var venueText = venueCell.textContent || '';
      if (/\bask\b/i.test(venueText)) side = 'ask';
      else if (/\bbid\b/i.test(venueText)) side = 'bid';
    }
    var statusCell = cellAt(tr, columns && columns.status) || tr.querySelector('td.st');
    var statusEl = statusCell ? (statusCell.querySelector('.lo-st') || statusCell) : null;
    var priceCell = cellAt(tr, columns && columns.price) || tr.querySelector('td.px');
    var initialCell = cellAt(tr, columns && columns.initial) || tr.querySelector('td.in');
    var filledCell = cellAt(tr, columns && columns.filled) || tr.querySelector('td.fl');
    var remainingCell = cellAt(tr, columns && columns.remaining) || tr.querySelector('td.rm');
    var fromCell = cellAt(tr, columns && columns.fromPrice);
    var fromText = fromCell ? (fromCell.textContent || '').replace(/\s+/g, ' ').trim() : '';
    if (!fromText) {
      var fromCells = tr.children;
      for (var f = 0; f < fromCells.length; f++) {
        var fromCandidate = (fromCells[f].textContent || '').replace(/\s+/g, ' ').trim();
        if (/^-?\d+(?:\.\d+)?%$/.test(fromCandidate)) {
          fromText = fromCandidate;
          break;
        }
      }
    }
    var endedCell = cellAt(tr, columns && columns.ended) || tr.querySelector('td.ed, td.end, td.et');
    var endedText = endedCell ? (endedCell.textContent || '').replace(/\s+/g, ' ').trim() : '';
    if (!endedText) {
      var cells = tr.children;
      for (var c = 0; c < cells.length; c++) {
        var candidate = (cells[c].textContent || '').replace(/\s+/g, ' ').trim();
        if (/^\d{1,2}[-/]\d{1,2}\s+\d{1,2}:\d{2}/.test(candidate) || /^\d{4}[-/]\d{1,2}[-/]\d{1,2}/.test(candidate)) {
          endedText = candidate;
          break;
        }
      }
    }
    var row = {
      venue: textOf(tr, 'td.vn .nm') || (venueCell ? firstText(venueCell) : ''),
      side: side,
      priceText: cellMoney(priceCell),
      initialText: cellMoney(initialCell),
      remainingText: cellMoney(remainingCell),
      filledText: cellMoney(filledCell),
      fromText: fromText,
      endedText: endedText,
      statusClass: statusEl ? String(statusEl.className || '') : '',
      statusText: statusEl ? (statusEl.textContent || '').trim() : ''
    };
    if (!row.priceText && !row.initialText && !row.statusClass && !row.statusText) return null;
    return row;
  }

  function readTable() {
    var tables = document.querySelectorAll('table.lo-bt');
    if (!tables.length) return { found: false, rows: [] };
    var rows = [];
    for (var t = 0; t < tables.length; t++) {
      var columns = headerMap(tables[t]);
      var body = tables[t].querySelectorAll('tbody tr');
      for (var r = 0; r < body.length; r++) {
        var parsed = readRow(body[r], columns);
        if (parsed) {
          parsed.rowIndex = rows.length;
          rows.push(parsed);
        }
      }
    }
    return { found: true, rows: rows };
  }

  function keepPageAwake() {
    try {
      Object.defineProperty(Document.prototype, 'hidden', {
        configurable: true,
        get: function () { return false; }
      });
      Object.defineProperty(Document.prototype, 'visibilityState', {
        configurable: true,
        get: function () { return 'visible'; }
      });
    } catch (err) {}
    window.addEventListener('visibilitychange', function (event) {
      event.stopImmediatePropagation();
    }, true);
  }

  function install() {
    if (window.__cgObserverInstalled) return;
    window.__cgObserverInstalled = true;
    keepPageAwake();

    function emit(type, payload) {
      var message = { type: type, payload: payload, ts: Date.now() };
      try {
        window.postMessage({ source: 'cg-observer', message: message }, window.location.origin);
      } catch (err) {}
      if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        try { window.flutter_inappwebview.callHandler('cgObserver', message); } catch (err) {}
      }
    }

    function plausiblePrice(symbol, n) {
      if (!(n > 0)) return false;
      if (symbol === 'BTC') return n > 1000 && n < 10000000;
      if (symbol === 'XAU') return n > 100 && n < 100000;
      if (symbol === 'XAG') return n > 1 && n < 10000;
      return n > 0 && n < 100000000;
    }

  function quoteHint(rows) {
    var quotes = [];
    (rows || []).forEach(function (row) {
      var price = Number(String(row.priceText || '').replace(/[$,]/g, ''));
      var match = String(row.fromText || '').replace(/\s/g, '').match(/(-?\d+(?:\.\d+)?)%/);
      if (!(price > 0) || !match) return;
      var factor = 1 + Number(match[1]) / 100;
      if (factor > 0) quotes.push(price / factor);
    });
    if (!quotes.length) return 0;
    quotes.sort(function (a, b) { return a - b; });
    return quotes[Math.floor((quotes.length - 1) / 2)];
  }

  function readDisplayedPrice(symbol, hint) {
    var table = document.querySelector('table.lo-bt');
    var nodes = document.querySelectorAll('span, b, strong, div');
    var best = null;
    for (var i = 0; i < nodes.length && i < 800; i++) {
      var node = nodes[i];
      if (!node || node.children.length > 2) continue;
      if (table && table.contains(node)) continue;
      var text = (node.textContent || '').trim();
      if (!/^\$?\d{1,3}(?:,\d{3})+(?:\.\d+)?$/.test(text) && !/^\$?\d+(?:\.\d+)?$/.test(text)) continue;
      var n = Number(text.replace(/[$,]/g, ''));
      if (!plausiblePrice(symbol, n)) continue;
      if (hint > 0 && Math.abs(n - hint) / hint > 0.003) continue;
      var rect = node.getBoundingClientRect();
      if (rect.width < 24 || rect.top < 0 || rect.top > 280) continue;
      if (!best || rect.top < best.top) best = { price: n, top: rect.top };
    }
    return best ? best.price : 0;
  }

  function pageSymbol() {
      var match = String(location.href).match(/large-orderbook-statistics\/([A-Za-z0-9]{2,20})/i);
      if (match) return match[1].toUpperCase();
      var title = String(document.title || '').toUpperCase();
      var named = title.match(/\b(XAU|XAG|BTC|ETH|SOL)\b/);
      return named ? named[1] : '';
    }

    var domQuiet = false;
    var lastDomEmit = 0;
    var tableWatch = new MutationObserver(function () {
      if (domQuiet) return;
      if (Date.now() - lastDomEmit < 2000) return;
      emitBook();
    });

    function watchTables() {
      var tables = document.querySelectorAll('table.lo-bt');
      for (var i = 0; i < tables.length; i++) {
        if (tables[i].__cgWatch) continue;
        tables[i].__cgWatch = true;
        tableWatch.observe(tables[i], { childList: true, subtree: true, characterData: true });
      }
    }

    function emitRows(rows) {
      var symbol = pageSymbol();
      var hint = quoteHint(rows);
      var shown = readDisplayedPrice(symbol, hint);
      emit('heartbeat', {
        href: String(location.href),
        symbol: symbol,
        title: String(document.title || ''),
        tableFound: true,
        rowCount: rows.length,
        marketPrice: shown || hint || 0
      });
      emit('dom', {
        href: String(location.href),
        symbol: symbol,
        found: true,
        marketPrice: shown || 0,
        rows: rows
      });
      watchTables();
    }

    function emitBook() {
      lastDomEmit = Date.now();
      var table = { found: false, rows: [] };
      try { table = readTable(); } catch (err) {}
      if (!table.found) {
        emit('heartbeat', {
          href: String(location.href),
          symbol: pageSymbol(),
          title: String(document.title || ''),
          tableFound: false,
          rowCount: 0,
          marketPrice: 0
        });
        return;
      }
      emitRows(table.rows);
    }

    var workOff = false;
    var columnPaused = false;

    function heartbeat() {
      if (workOff || columnPaused || domQuiet) return;
      emitBook();
    }

    window.addEventListener('message', function (event) {
      if (event.source !== window) return;
      var data = event.data;
      if (!data || data.source !== 'cg-observer-control') return;
      if (data.type === 'pause') {
        columnPaused = true;
        return;
      }
      if (data.type === 'off') {
        workOff = true;
        return;
      }
      if (data.type === 'quiet') {
        workOff = false;
        domQuiet = true;
        return;
      }
      if (data.type === 'live') {
        domQuiet = false;
        return;
      }
      if (data.type === 'resume') {
        columnPaused = false;
        if (!workOff && !domQuiet) heartbeat();
        return;
      }
      if (data.type === 'tick' || data.type === 'rescan') {
        workOff = false;
        domQuiet = false;
        columnPaused = false;
        heartbeat();
        return;
      }
      if (workOff || columnPaused || domQuiet) return;
      if (data.type === 'wallet') readHyperliquid(data.address);
    });

    function readHyperliquid(address) {
      var account = String(address || '').trim().toLowerCase();
      var found = account.match(/0x[a-f0-9]{40}/);
      if (!found) return;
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
      function post(payload) {
        return fetch('https://api.hyperliquid.xyz/info', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload)
        }).then(function (res) {
          if (!res.ok) throw new Error('http');
          return res.json();
        });
      }
      loadBooks(post, found[0]).then(function (books) {
        window.postMessage({
          source: 'cg-observer',
          message: {
            type: 'wallet',
            address: found[0],
            orders: books.orders,
            positions: books.positions
          }
        }, window.location.origin);
      }).catch(function () {
        window.postMessage({
          source: 'cg-observer',
          message: { type: 'wallet', address: found[0], error: 'Could not read his orders' }
        }, window.location.origin);
      });
    }

    var originalParse = JSON.parse;
    JSON.parse = function (text, reviver) {
      var value = originalParse.call(this, text, reviver);
      try {
        var orders = extractOrders(value);
        if (orders && !workOff) {
          if (orders.length > 4000) {
            orders.sort(function (a, b) {
              return (b.endMs || b.snapMs || 0) - (a.endMs || a.snapMs || 0);
            });
            orders = orders.slice(0, 4000);
          }
          emit('orders', {
            source: 'network',
            href: String(location.href),
            symbol: pageSymbol(),
            orders: orders
          });
        }
      } catch (err) {
        emit('script-error', { message: String(err && err.message ? err.message : err) });
      }
      return value;
    };

    heartbeat();
    setInterval(heartbeat, 10000);
    emit('ready', { href: String(location.href) });
  }

  return { extractOrders: extractOrders, install: install, classifyReady: true };
});
