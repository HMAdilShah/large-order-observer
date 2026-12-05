const assert = require('assert');
const observer = require('./observer.js');

const orders = observer.extractOrders([
  {
    instrument: { name: '6:XAUUSDT:USDT:1', exName: 'Binance' },
    list: [
      {
        id: 9,
        price: 4100,
        startUsd: 1500000,
        volUsd: 200000,
        side: 2,
        startTime: 1700000000000,
        endTime: 1700000005000
      }
    ]
  }
]);

assert.ok(orders);
assert.strictEqual(orders.length, 1);
assert.strictEqual(orders[0].exchange, 'Binance');
assert.strictEqual(orders[0].market, 'Perpetual');
assert.strictEqual(orders[0].side, 'bid');
assert.strictEqual(orders[0].id, '6-perp/9');
assert.strictEqual(orders[0].endMs, 1700000005000);
assert.strictEqual(observer.extractOrders({ unrelated: true }), null);

console.log('observer ok');
