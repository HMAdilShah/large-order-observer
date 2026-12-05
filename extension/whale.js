/*
 * Runs on the Coinglass Hyperliquid address page and reads the same public
 * open orders and positions that page shows.
 */
(function () {
  function account() {
    var match = String(location.pathname || '').match(/hyperliquid\/(0x[a-f0-9]{40})/i);
    return match ? match[1].toLowerCase() : '';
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

  function publish(address) {
    loadBooks(post, address).then(function (books) {
      window.postMessage({
        source: 'cg-observer',
        message: {
          type: 'wallet',
          address: address,
          orders: books.orders,
          positions: books.positions
        }
      }, window.location.origin);
    }).catch(function () {});
  }

  function read(address) {
    var found = account();
    var given = String(address || '').toLowerCase().match(/0x[a-f0-9]{40}/);
    if (given) found = given[0];
    if (found) publish(found);
  }

  read();
  setInterval(function () { read(); }, 20000);
  window.addEventListener('message', function (event) {
    if (event.source !== window) return;
    var data = event.data;
    if (!data || data.source !== 'cg-observer-control' || data.type !== 'wallet') return;
    read(data.address);
  });
})();
