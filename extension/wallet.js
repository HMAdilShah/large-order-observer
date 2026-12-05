/*
 * Turns a public Hyperliquid wallet's open orders into a short trend:
 * which way he is opening, the resting book, and the positions he holds.
 */
(function (root, factory) {
  var api = factory();
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  root.LargeOrderWallet = api;
})(typeof self !== 'undefined' ? self : this, function () {
  var WINDOW_MS = 30 * 60 * 1000;
  var TREND_CAP = 800;

  function cleanAddress(value) {
    var text = String(value || '').trim().toLowerCase();
    var fromLink = text.match(/hyperliquid\/(0x[a-f0-9]{40})/);
    if (fromLink) return fromLink[1];
    var bare = text.match(/0x[a-f0-9]{40}/);
    return bare ? bare[0] : '';
  }

  function displayCoin(coin) {
    var text = String(coin || '');
    var mark = text.lastIndexOf(':');
    if (mark !== -1) return '@' + text.slice(mark + 1).toLowerCase();
    return text;
  }

  function compact(order) {
    if (!order) return null;
    var oid = String(order.oid || '');
    if (!oid) return null;
    var rawSide = order.side;
    var side = rawSide === 'B' || rawSide === 'bid' ? 'bid' : rawSide === 'A' || rawSide === 'ask' ? 'ask' : '';
    if (!side) return null;
    var px = Number(order.limitPx != null ? order.limitPx : order.px);
    var sz = Number(order.sz);
    var usd = px > 0 && sz > 0 ? px * sz : Number(order.usd) || 0;
    return {
      oid: oid,
      coin: displayCoin(order.coin),
      market: focusMarket(order.coin),
      side: side,
      px: px > 0 ? px : 0,
      usd: usd > 0 ? usd : 0,
      at: Number(order.timestamp || order.at) || 0
    };
  }

  function focusMarket(coin) {
    var name = displayCoin(coin).toLowerCase();
    if (name.charAt(0) === '@') name = name.slice(1);
    if (name === 'gold' || name === 'xau') return 'gold';
    if (name === 'silver' || name === 'xag') return 'silver';
    if (name === 'btc' || name === 'bitcoin') return 'btc';
    return '';
  }

  function rankCoins(map) {
    return Object.keys(map).map(function (key) { return map[key]; }).sort(function (a, b) {
      var gap = Math.abs(b.buyUsd - b.sellUsd) - Math.abs(a.buyUsd - a.sellUsd);
      if (gap) return gap;
      return (b.buyUsd + b.sellUsd) - (a.buyUsd + a.sellUsd);
    }).slice(0, 8);
  }

  function sumRows(rows) {
    var buyUsd = 0;
    var sellUsd = 0;
    var buyCount = 0;
    var sellCount = 0;
    var coins = {};
    (rows || []).forEach(function (row) {
      if (!row) return;
      if (!coins[row.coin]) coins[row.coin] = { coin: row.coin, buyUsd: 0, sellUsd: 0 };
      if (row.side === 'bid') {
        buyUsd += row.usd;
        buyCount += 1;
        coins[row.coin].buyUsd += row.usd;
      } else if (row.side === 'ask') {
        sellUsd += row.usd;
        sellCount += 1;
        coins[row.coin].sellUsd += row.usd;
      }
    });
    return {
      buyUsd: buyUsd,
      sellUsd: sellUsd,
      buyCount: buyCount,
      sellCount: sellCount,
      coins: rankCoins(coins),
      all: Object.keys(coins).map(function (key) { return coins[key]; })
    };
  }

  function bookOf(orders) {
    var rows = [];
    (orders || []).forEach(function (order) {
      var row = compact(order);
      if (row) rows.push(row);
    });
    var totals = sumRows(rows);
    rows.sort(function (a, b) { return b.at - a.at; });
    totals.latest = rows.slice(0, 12);
    return totals;
  }

  function blankSpot(market) {
    return {
      market: market,
      coin: market === 'btc' ? 'BTC' : '@' + market,
      side: '',
      buyUsd: 0,
      sellUsd: 0,
      count: 0
    };
  }

  function spotlightOf(orders, now) {
    var rows = [];
    (orders || []).forEach(function (order) {
      var row = compact(order);
      if (row && row.market) rows.push(row);
    });
    var newest = 0;
    rows.forEach(function (row) { if (row.at > newest) newest = row.at; });
    var anchor = Math.max(newest, Number(now) || 0);
    var cut = anchor - WINDOW_MS;
    var spots = { gold: blankSpot('gold'), silver: blankSpot('silver'), btc: blankSpot('btc') };
    var latest = [];
    rows.forEach(function (row) {
      if (row.at < cut) return;
      var spot = spots[row.market];
      if (row.side === 'bid') spot.buyUsd += row.usd;
      else if (row.side === 'ask') spot.sellUsd += row.usd;
      spot.count += 1;
      spot.coin = row.coin;
      latest.push(row);
    });
    Object.keys(spots).forEach(function (key) {
      var spot = spots[key];
      if (!(spot.buyUsd > 0) && !(spot.sellUsd > 0)) return;
      if (spot.buyUsd === spot.sellUsd) spot.side = 'neutral';
      else spot.side = spot.buyUsd > spot.sellUsd ? 'bid' : 'ask';
    });
    latest.sort(function (a, b) { return b.at - a.at; });
    return { spots: spots, latest: latest };
  }

  function positionRows(positions) {
    var rows = [];
    (positions || []).forEach(function (item) {
      var position = item && item.position ? item.position : item;
      if (!position) return;
      var size = Number(position.szi);
      var value = Math.abs(Number(position.positionValue) || 0);
      if (!size || !(value > 0)) return;
      rows.push({
        coin: displayCoin(position.coin),
        side: size > 0 ? 'bid' : 'ask',
        usd: value
      });
    });
    rows.sort(function (a, b) { return b.usd - a.usd; });
    var shorts = [];
    var longs = [];
    rows.forEach(function (row) {
      if (row.side === 'ask' && shorts.length < 6) shorts.push(row);
      if (row.side === 'bid' && longs.length < 6) longs.push(row);
    });
    return shorts.concat(longs);
  }

  function holdOf(positions) {
    var longUsd = 0;
    var shortUsd = 0;
    var longCount = 0;
    var shortCount = 0;
    (positions || []).forEach(function (item) {
      var position = item && item.position ? item.position : item;
      if (!position) return;
      var size = Number(position.szi);
      var value = Math.abs(Number(position.positionValue) || 0);
      if (!size || !(value > 0)) return;
      if (size > 0) {
        longUsd += value;
        longCount += 1;
      } else {
        shortUsd += value;
        shortCount += 1;
      }
    });
    return { longUsd: longUsd, shortUsd: shortUsd, longCount: longCount, shortCount: shortCount };
  }

  function lean(buy, sell) {
    buy = Number(buy) || 0;
    sell = Number(sell) || 0;
    if (!(buy > 0) && !(sell > 0)) return '';
    if (buy > sell * 1.15) return 'bid';
    if (sell > buy * 1.15) return 'ask';
    return 'neutral';
  }

  function emptyState() {
    return {
      address: '',
      primed: false,
      oids: {},
      trend: [],
      book: null,
      hold: null,
      at: 0,
      error: '',
      focus: ''
    };
  }

  function atCoin(coin) {
    var name = displayCoin(coin);
    return name.charAt(0) === '@' && /[a-z]/i.test(name.slice(1));
  }

  function note(state, orders, positions, now) {
    var clock = now || Date.now();
    var prior = state || emptyState();
    var known = prior.oids || {};
    var primed = !!prior.primed;
    var trend = (prior.trend || []).slice();
    var cut = clock - WINDOW_MS;
    var next = {};
    var source = orders || [];
    var useAt = source.some(function (order) { return order && atCoin(order.coin); })
      || (positions || []).some(function (item) {
        var position = item && item.position ? item.position : item;
        return position && atCoin(position.coin);
      });
    if (useAt) {
      orders = source.filter(function (order) { return order && atCoin(order.coin); });
      if (positions) {
        positions = positions.filter(function (item) {
          var position = item && item.position ? item.position : item;
          return position && atCoin(position.coin);
        });
      }
      trend = trend.filter(function (row) { return row && atCoin(row.coin); });
    }
    (orders || []).forEach(function (order) {
      var row = compact(order);
      if (!row) return;
      next[row.oid] = 1;
      var opened = primed ? !known[row.oid] : row.at >= cut;
      if (opened) trend.push(row);
    });
    var seen = {};
    var kept = [];
    for (var i = trend.length - 1; i >= 0; i--) {
      var item = trend[i];
      if (!(item.at >= cut) || seen[item.oid]) continue;
      seen[item.oid] = 1;
      kept.push(item);
      if (kept.length >= TREND_CAP) break;
    }
    kept.reverse();
    var book = bookOf(orders);
    var spotlight = spotlightOf(source, clock);
    var seenLatest = {};
    var front = [];
    ['gold', 'silver', 'btc'].forEach(function (key) {
      var taken = 0;
      spotlight.latest.forEach(function (row) {
        if (taken >= 2 || !row || row.market !== key || seenLatest[row.oid]) return;
        seenLatest[row.oid] = 1;
        front.push(row);
        taken += 1;
      });
    });
    var mergedLatest = front.slice();
    (book.latest || []).forEach(function (row) {
      if (!row || row.market || seenLatest[row.oid] || mergedLatest.length >= 14) return;
      seenLatest[row.oid] = 1;
      mergedLatest.push(row);
    });
    book.latest = mergedLatest;
    book.spotlight = spotlight.spots;
    return {
      address: prior.address || '',
      primed: true,
      oids: next,
      trend: kept,
      book: book,
      hold: positions ? holdOf(positions) : (prior.hold || holdOf([])),
      positions: positions ? positionRows(positions) : (prior.positions || []),
      at: clock,
      error: '',
      focus: useAt ? 'at' : (prior.focus || '')
    };
  }

  function view(state, now) {
    var current = state || emptyState();
    var clock = now || Date.now();
    var trend = sumRows((current.trend || []).filter(function (row) {
      return row.at >= clock - WINDOW_MS;
    }));
    var book = current.book || { buyUsd: 0, sellUsd: 0, buyCount: 0, sellCount: 0, latest: [], coins: [] };
    return {
      address: current.address || '',
      at: current.at || 0,
      error: current.error || '',
      primed: !!current.primed,
      opening: lean(trend.buyUsd, trend.sellUsd),
      holding: lean(current.hold && current.hold.longUsd, current.hold && current.hold.shortUsd),
      trend: {
        buyUsd: trend.buyUsd,
        sellUsd: trend.sellUsd,
        buyCount: trend.buyCount,
        sellCount: trend.sellCount
      },
      book: {
        buyUsd: book.buyUsd || 0,
        sellUsd: book.sellUsd || 0,
        buyCount: book.buyCount || 0,
        sellCount: book.sellCount || 0
      },
      hold: current.hold || { longUsd: 0, shortUsd: 0, longCount: 0, shortCount: 0 },
      latest: book.latest || [],
      spotlight: book.spotlight || { gold: blankSpot('gold'), silver: blankSpot('silver'), btc: blankSpot('btc') },
      coins: trend.buyCount || trend.sellCount ? trend.coins : (book.coins || []),
      items: book.all || book.coins || [],
      directions: current.positions || [],
      focus: current.focus || ''
    };
  }

  return {
    cleanAddress: cleanAddress,
    emptyState: emptyState,
    note: note,
    view: view,
    lean: lean
  };
});
