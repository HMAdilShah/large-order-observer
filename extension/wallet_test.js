const assert = require('assert');
const api = require('./wallet.js');

const clock = new Date(2026, 11, 1, 20, 41).getTime();
const address = '0xecb63caa47c7c4e77f60f1ce858cf28dc2b82b00';

assert.strictEqual(api.cleanAddress(address), address);
assert.strictEqual(
  api.cleanAddress('https://www.coinglass.com/hyperliquid/' + address),
  address
);
assert.strictEqual(api.cleanAddress('0x123'), '');

const resting = [
  { oid: 1, coin: 'HYPE', side: 'B', limitPx: '69.3', sz: '10', timestamp: clock - 10 * 60 * 1000 },
  { oid: 2, coin: 'HYPE', side: 'A', limitPx: '70', sz: '10', timestamp: clock - 10 * 60 * 1000 },
  { oid: 3, coin: 'BTC', side: 'A', limitPx: '90000', sz: '1', timestamp: clock - 2 * 60 * 60 * 1000 }
];
const first = api.note({ address: address, oids: {}, trend: [], primed: false }, resting, [
  { position: { coin: 'BTC', szi: '1', positionValue: '90000' } },
  { position: { coin: 'ETH', szi: '-2', positionValue: '400000' } }
], clock);
assert.strictEqual(first.primed, true);
assert.strictEqual(first.trend.length, 2);
assert.ok(!first.trend.some(function (row) { return row.oid === '3'; }));
assert.strictEqual(first.book.buyUsd, 693);
assert.strictEqual(first.book.sellUsd, 700 + 90000);
assert.strictEqual(first.hold.longCount, 1);
assert.strictEqual(first.hold.shortUsd, 400000);
assert.strictEqual(first.positions[0].coin, 'ETH');
assert.strictEqual(first.positions[0].side, 'ask');
assert.strictEqual(api.view(first, clock).directions[0].coin, 'ETH');

const again = api.note(first, resting, null, clock + 1000);
assert.strictEqual(again.trend.length, 2);

const opened = resting.concat([
  { oid: 4, coin: 'PUMP', side: 'B', limitPx: '0.002925', sz: '28036', timestamp: clock + 60 * 1000 },
  { oid: 5, coin: 'PUMP', side: 'B', limitPx: '0.00293', sz: '100000', timestamp: clock + 60 * 1000 }
]);
const next = api.note(again, opened, null, clock + 60 * 1000);
assert.strictEqual(next.trend.filter(function (row) { return row.oid === '4' || row.oid === '5'; }).length, 2);
const shown = api.view(next, clock + 60 * 1000);
assert.strictEqual(shown.opening, 'bid');
assert.strictEqual(shown.holding, 'ask');
assert.strictEqual(shown.latest[0].coin, 'PUMP');
assert.ok(shown.latest[0].usd > 80 && shown.latest[0].usd < 83);
assert.strictEqual(shown.coins[0].coin, 'PUMP');

const sells = api.note({ address: address, primed: false, oids: {}, trend: [] }, [
  { oid: 9, coin: 'ZEC', side: 'A', limitPx: '842.51', sz: '2.83', timestamp: clock - 1000 }
], [], clock);
assert.strictEqual(api.view(sells, clock).opening, 'ask');

const atBook = api.note({ address: address, primed: false, oids: {}, trend: [] }, [
  { oid: 11, coin: 'ETH', side: 'A', limitPx: '3000', sz: '10', timestamp: clock - 1000 },
  { oid: 12, coin: 'xyz:SILVER', side: 'B', limitPx: '30', sz: '100', timestamp: clock - 1000 },
  { oid: 13, coin: 'xyz:GOLD', side: 'A', limitPx: '4000', sz: '1', timestamp: clock - 1000 },
  { oid: 14, coin: '@702', side: 'B', limitPx: '158', sz: '10', timestamp: clock - 1000 },
  { oid: 15, coin: 'BTC', side: 'B', limitPx: '90000', sz: '0.1', timestamp: clock - 1000 },
  { oid: 16, coin: 'xyz:GOLD', side: 'B', limitPx: '4000', sz: '10', timestamp: clock - 2 * 60 * 60 * 1000 }
], [
  { position: { coin: 'ETH', szi: '-2', positionValue: '400000' } },
  { position: { coin: 'xyz:SILVER', szi: '3', positionValue: '177000' } },
  { position: { coin: 'xyz:SP500', szi: '-10', positionValue: '13000000' } }
], clock);
const atView = api.view(atBook, clock);
assert.strictEqual(atView.focus, 'at');
assert.ok(!atView.latest.some(function (row) { return row.coin === 'ETH'; }));
assert.ok(atView.latest.some(function (row) { return row.coin === '@silver' && row.side === 'bid'; }));
assert.ok(!atView.latest.some(function (row) { return row.coin === '@702'; }));
assert.strictEqual(atView.directions[0].coin, '@sp500');
assert.ok(atView.directions.some(function (row) { return row.coin === '@silver' && row.side === 'bid'; }));
assert.ok(!atView.directions.some(function (row) { return row.coin === 'ETH'; }));
assert.strictEqual(atView.hold.shortUsd, 13000000);
assert.strictEqual(atView.hold.longUsd, 177000);
assert.strictEqual(atView.spotlight.gold.side, 'ask');
assert.strictEqual(atView.spotlight.gold.sellUsd, 4000);
assert.strictEqual(atView.spotlight.silver.side, 'bid');
assert.strictEqual(atView.spotlight.btc.side, 'bid');
assert.strictEqual(atView.spotlight.btc.buyUsd, 9000);
assert.strictEqual(atView.latest[0].market, 'gold');
assert.strictEqual(atView.latest[1].market, 'silver');
assert.strictEqual(atView.latest[2].coin, 'BTC');
assert.ok(!atView.latest.some(function (row) { return row.oid === '16'; }));

console.log('wallet ok');
