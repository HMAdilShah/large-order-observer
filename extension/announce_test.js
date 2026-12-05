const assert = require('assert');
const api = require('./announce.js');

const settings = {
  announceFilled: true,
  announceCancelled: true,
  announcePartial: false,
  minUsd: 0
};

function order(patch) {
  return Object.assign({
    id: '6-perp/1',
    symbol: 'XAU',
    exchange: 'Binance',
    market: 'Perpetual',
    side: 'bid',
    price: 4100,
    initialUsd: 1500000,
    filledUsd: 0,
    endMs: null
  }, patch);
}

const state = api.emptyState();
const t0 = 1_000_000;
assert.strictEqual(api.ingest(state, [order({})], settings, t0).length, 0);
assert.strictEqual(state.primed, false);
assert.strictEqual(api.ingest(state, [order({})], settings, t0 + 16000).length, 0);
assert.strictEqual(state.primed, true);

const cancelled = api.ingest(
  state,
  [order({ endMs: t0 + 20000, filledUsd: 200000 })],
  settings,
  t0 + 20000
);
assert.strictEqual(cancelled.length, 1);
assert.strictEqual(cancelled[0].kind, 'cancelled');
assert.strictEqual(api.ingest(state, [order({ endMs: t0 + 20000, filledUsd: 200000 })], settings, t0 + 21000).length, 0);

const filled = api.ingest(
  state,
  [order({ id: '6-perp/2', endMs: t0 + 30000, price: 4300, filledUsd: 1500000 })],
  settings,
  t0 + 30000
);
assert.strictEqual(filled.length, 1);
assert.strictEqual(filled[0].kind, 'filled');
assert.ok(api.speechText(filled[0]).includes('gold order filled'));
assert.ok(api.speechText(cancelled[0]).includes('gold order cancelled'));

const quiet = api.emptyState();
quiet.startedAt = t0;
quiet.firstSnapshotAt = t0;
quiet.primed = true;
const off = api.ingest(
  quiet,
  [order({ id: 'x', endMs: t0 + 1000, filledUsd: 1000 })],
  Object.assign({}, settings, { announceCancelled: false }),
  t0 + 1000
);
assert.strictEqual(off.length, 0);

const sized = api.emptyState();
sized.startedAt = t0;
sized.firstSnapshotAt = t0;
sized.primed = true;
const tooSmall = api.ingest(
  sized,
  [order({ id: 'fill-small', endMs: t0 + 1000, initialUsd: 500000, filledUsd: 500000 })],
  Object.assign({}, settings, { announceCancelled: false, minFilledUsd: 1000000 }),
  t0 + 1000
);
assert.strictEqual(tooSmall.length, 0);
const bigEnough = api.ingest(
  sized,
  [order({ id: 'fill-big', endMs: t0 + 2000, initialUsd: 2000000, filledUsd: 1800000 })],
  Object.assign({}, settings, { minUsd: 1000000, minFilledUsd: 1000000 }),
  t0 + 2000
);
assert.strictEqual(bigEnough.length, 1);
assert.strictEqual(bigEnough[0].kind, 'filled');

const cancelState = api.emptyState();
cancelState.startedAt = t0;
cancelState.firstSnapshotAt = t0;
cancelState.primed = true;
const cancelDespiteFillMinimum = api.ingest(
  cancelState,
  [order({ id: 'cancel-1', endMs: t0 + 1000, filledUsd: 100000 })],
  Object.assign({}, settings, { minUsd: 1000000, minFilledUsd: 1000000 }),
  t0 + 1000
);
assert.strictEqual(cancelDespiteFillMinimum.length, 1);
assert.strictEqual(cancelDespiteFillMinimum[0].kind, 'cancelled');

const visible = api.emptyState();
visible.startedAt = t0;
visible.primed = true;
const rows = api.domOrders([{
  venue: 'Binance Perpetual',
  side: 'bid',
  priceText: '4,100',
  initialText: '$1.5M',
  filledText: '$0.2M',
  statusClass: 'lo-st live',
  statusText: 'Live'
}], 'XAU');
assert.strictEqual(rows.length, 1);
assert.strictEqual(rows[0].initialUsd, 1500000);
assert.strictEqual(api.ingest(visible, rows, settings, t0 + 1000).length, 0);
rows[0].status = 'filled';
rows[0].filledUsd = 1500000;
const seen = api.ingest(visible, rows, settings, t0 + 2000);
assert.strictEqual(seen.length, 1);
assert.strictEqual(seen[0].kind, 'filled');

const scrolled = api.emptyState();
scrolled.startedAt = t0;
scrolled.primed = true;
const alreadyDone = api.domOrders([{
  venue: 'OKX Spot',
  side: 'ask',
  priceText: '100',
  initialText: '2M',
  filledText: '2M',
  statusClass: 'lo-st filled',
  statusText: 'Filled'
}], 'BTC');
assert.strictEqual(api.ingest(scrolled, alreadyDone, settings, t0 + 1000).length, 1);
assert.strictEqual(api.ingest(scrolled, alreadyDone, settings, t0 + 2000).length, 0);

const voice = api.pickFemaleVoice([
  { voiceName: 'Alex', lang: 'en-US', gender: 'male' },
  { voiceName: 'Samantha', lang: 'en-US', gender: 'female' },
  { voiceName: 'Samantha (Enhanced)', lang: 'en-US', gender: 'female' }
]);
assert.strictEqual(voice, 'Samantha (Enhanced)');

const gold = api.emptyState();
gold.startedAt = t0;
gold.firstSnapshotAt = t0;
gold.primed = true;
const silver = api.emptyState();
silver.startedAt = t0;
silver.firstSnapshotAt = t0;
silver.primed = true;
const goldFill = api.ingest(
  gold,
  [order({ id: 'gold', symbol: 'XAU', endMs: t0 + 1000, filledUsd: 1500000 })],
  settings,
  t0 + 1000
);
const silverFill = api.ingest(
  silver,
  [order({ id: 'silver', symbol: 'XAG', endMs: t0 + 1000, price: 31, filledUsd: 1500000 })],
  settings,
  t0 + 1000
);
assert.strictEqual(goldFill.length, 1);
assert.strictEqual(silverFill.length, 1);
assert.ok(api.speechText(goldFill[0]).includes('gold order filled'));
assert.ok(api.speechText(silverFill[0]).includes('silver order filled'));

const repeatBook = api.emptyState();
repeatBook.startedAt = t0;
repeatBook.primed = true;
const samePriceFirst = api.ingest(
  repeatBook,
  [order({ id: 'wall-a', endMs: t0 + 1000, filledUsd: 1500000 })],
  settings,
  t0 + 1000
);
const samePriceNext = api.ingest(
  repeatBook,
  [order({ id: 'wall-b', endMs: t0 + 5000, filledUsd: 1500000 })],
  settings,
  t0 + 5000
);
assert.strictEqual(samePriceFirst.length, 1);
assert.strictEqual(samePriceNext.length, 0);
const otherPrice = api.ingest(
  repeatBook,
  [order({ id: 'wall-c', endMs: t0 + 8000, price: 4200, filledUsd: 1500000 })],
  settings,
  t0 + 8000
);
assert.strictEqual(otherPrice.length, 1);

const documentText = api.transcriptDocument([
  { at: 2000, kind: 'cancelled', symbol: 'XAG', text: 'silver order cancelled. Binance Perpetual.' },
  { at: 1000, kind: 'filled', symbol: 'XAU', text: 'gold order filled. Binance Perpetual.' }
], function (at) { return at === 1000 ? '01:00' : '02:00'; });
const repaired = api.reconcileOrder({ initialUsd: 8820000, filledUsd: 11800000 });
assert.strictEqual(repaired.initialUsd, 8820000);
assert.strictEqual(repaired.filledUsd, 11800000);
const alreadySane = api.reconcileOrder({ initialUsd: 1500000, filledUsd: 1200000 });
assert.strictEqual(alreadySane.initialUsd, 1500000);
assert.strictEqual(alreadySane.filledUsd, 1200000);

const silverBook = api.emptyState();
silverBook.startedAt = t0;
silverBook.primed = true;
const silverFixed = api.ingest(
  silverBook,
  [order({ id: 'ag-swap', symbol: 'XAG', endMs: t0 + 4000, initialUsd: 800000, filledUsd: 2400000 })],
  settings,
  t0 + 4000
);
assert.strictEqual(silverFixed.length, 1);
assert.strictEqual(silverFixed[0].kind, 'filled');
assert.strictEqual(silverFixed[0].order.initialUsd, 800000);
assert.strictEqual(silverFixed[0].order.filledUsd, 2400000);

assert.ok(documentText.indexOf('01:00  XAU  Filled') === 0);
assert.ok(documentText.includes('gold order filled'));
assert.ok(documentText.includes('02:00  XAG  Cancelled'));
assert.ok(documentText.includes('silver order cancelled'));

const btcPage = api.domOrders([
  {
    venue: 'Bitget Perp',
    side: 'bid',
    priceText: '58,750.0',
    initialText: '$8.82M',
    filledText: '$11.8M',
    statusClass: 'lo-st filled',
    statusText: 'Filled'
  },
  {
    venue: 'Gate Perp',
    side: 'bid',
    priceText: '57,890.0',
    initialText: '$5.21M',
    filledText: '$4,475',
    statusClass: 'lo-st cancelled',
    statusText: 'Cancelled'
  },
  {
    venue: 'Binance Perp',
    side: 'ask',
    priceText: '58,600.0',
    initialText: '$12.4M',
    filledText: '$16.4M',
    statusClass: 'lo-st filled',
    statusText: 'Filled'
  }
], 'BTC');
assert.strictEqual(btcPage[0].initialUsd, 8820000);
assert.strictEqual(btcPage[0].filledUsd, 11800000);
assert.strictEqual(btcPage[0].status, 'filled');
assert.strictEqual(btcPage[1].filledUsd, 4475);
assert.strictEqual(btcPage[1].status, 'cancelled');
assert.strictEqual(btcPage[2].side, 'ask');
assert.strictEqual(btcPage[2].filledUsd, 16400000);
const btcBook = api.emptyState();
btcBook.startedAt = t0;
btcBook.primed = true;
assert.strictEqual(api.ingest(btcBook, btcPage, settings, t0 + 1000).length, 3);
assert.strictEqual(api.ingest(btcBook, btcPage, settings, t0 + 2000).length, 0);
assert.strictEqual(api.ingest(btcBook, [order({
  id: 'btc-again',
  symbol: 'BTC',
  exchange: 'Bitget',
  side: 'bid',
  price: 58750.4,
  initialUsd: 8824000,
  filledUsd: 11820000,
  endMs: t0 + 3000
})], settings, t0 + 3000).length, 0);
const exactFill = api.ingest(btcBook, [order({
  id: 'btc-exact',
  symbol: 'BTC',
  side: 'bid',
  price: 58059,
  initialUsd: 5000000,
  filledUsd: 5000000,
  endMs: t0 + 4000
})], settings, t0 + 4000);
assert.strictEqual(exactFill.length, 1);
assert.strictEqual(exactFill[0].kind, 'filled');
const tinyAsk = api.ingest(btcBook, [order({
  id: 'btc-tiny',
  symbol: 'BTC',
  side: 'ask',
  price: 58170,
  initialUsd: 7160000,
  filledUsd: 6,
  endMs: t0 + 5000
})], settings, t0 + 5000);
assert.strictEqual(tinyAsk.length, 1);
assert.strictEqual(tinyAsk[0].kind, 'cancelled');
assert.strictEqual(tinyAsk[0].order.filledUsd, 6);

const spokenText = 'silver order filled. Binance Perpetual. Bid side. Price 31.2. Initial size 1.5 million dollars. Filled amount 1.2 million dollars.';
const fromText = api.wallKey({ text: spokenText });
const fromOrder = api.wallKey({ symbol: 'XAG', side: 'bid', price: 31.22, initialUsd: 1520000 });
assert.strictEqual(fromText, fromOrder);
const loggedBook = api.emptyState();
loggedBook.startedAt = t0;
loggedBook.primed = true;
loggedBook.spoken[fromText] = 1;
assert.strictEqual(api.ingest(loggedBook, [order({
  id: 'spoken-again',
  symbol: 'XAG',
  side: 'bid',
  price: 31.24,
  initialUsd: 1500000,
  filledUsd: 1200000,
  endMs: t0 + 1000
})], settings, t0 + 1000).length, 0);

const clock = new Date(2026, 11, 1, 2, 39).getTime();
assert.strictEqual(api.parseEnded('12-01 02:15', clock), new Date(2026, 11, 1, 2, 15).getTime());
assert.strictEqual(api.parseEnded('11-30 23:09', clock), new Date(2026, 10, 30, 23, 9).getTime());
assert.strictEqual(api.parseEnded('12-31 23:00', new Date(2026, 0, 2, 1, 0).getTime()), new Date(2025, 11, 31, 23, 0).getTime());
const endedRow = api.domOrders([{
  venue: 'Bitget Perp',
  side: 'bid',
  priceText: '58,750.0',
  initialText: '$8.82M',
  filledText: '$11.8M',
  endedText: '12-01 02:15',
  statusClass: 'lo-st filled',
  statusText: 'Filled'
}], 'BTC', clock);
assert.strictEqual(endedRow[0].endMs, new Date(2026, 11, 1, 2, 15).getTime());
const timedBook = api.emptyState();
timedBook.startedAt = t0;
timedBook.primed = true;
const timed = api.ingest(timedBook, [order({
  id: 'ended-time',
  price: 59000,
  endMs: t0 + 60000,
  filledUsd: 1500000
})], settings, t0 + 90000);
assert.strictEqual(timed.length, 1);
assert.strictEqual(timed[0].at, t0 + 60000);

const quote = api.quoteFrom(58750, '-0.18%');
assert.ok(Math.abs(quote - (58750 / 0.9982)) < 0.001);
const live = api.marketPrice([
  { priceText: '58,750.0', fromText: '-0.18%' },
  { priceText: '58,782.1', fromText: '-0.12%' },
  { priceText: '58,600.0', fromText: '-0.43%' }
]);
assert.ok(live > 58800 && live < 59000);

const now = 5_000_000;
const bullish = api.opinion({
  now: now,
  entries: [
    { at: now - 60 * 1000, side: 'bid', kind: 'filled', filledUsd: 5000000 },
    { at: now - 60 * 1000, side: 'ask', kind: 'filled', filledUsd: 400000 }
  ]
});
assert.strictEqual(bullish.direction, 'bullish');
const bearish = api.opinion({
  now: now,
  entries: [
    { at: now - 60 * 1000, side: 'ask', kind: 'filled', filledUsd: 8000000 },
    { at: now - 60 * 1000, side: 'bid', kind: 'filled', filledUsd: 300000 }
  ]
});
assert.strictEqual(bearish.direction, 'bearish');
const call = api.speechText({
  kind: 'filled',
  at: now,
  order: {
    symbol: 'BTC',
    side: 'bid',
    exchange: 'Binance',
    market: 'Perpetual',
    price: 58750,
    initialUsd: 8820000,
    filledUsd: 11800000
  },
  entries: [
    { at: now - 2 * 60 * 1000, side: 'bid', kind: 'filled', filledUsd: 6000000 },
    { at: now - 2 * 60 * 1000, side: 'ask', kind: 'filled', filledUsd: 500000 }
  ]
});
assert.ok(call.includes('bitcoin order filled'));
assert.strictEqual(api.readyLine({
  symbol: 'BTC',
  side: 'bid',
  initialUsd: 8820000,
  filledUsd: 11800000
}, { direction: 'bullish' }), 'btc 11.8 million buy, bullish');
const sellerHit = api.speechText({
  kind: 'filled',
  at: now,
  order: {
    symbol: 'BTC',
    side: 'ask',
    exchange: 'Binance',
    market: 'Perpetual',
    price: 58600,
    initialUsd: 12400000,
    filledUsd: 16400000
  },
  entries: [
    { at: now - 2 * 60 * 1000, side: 'ask', kind: 'filled', filledUsd: 9000000 },
    { at: now - 2 * 60 * 1000, side: 'bid', kind: 'filled', filledUsd: 400000 }
  ]
});
assert.strictEqual(api.readyLine({
  symbol: 'XAU',
  side: 'ask',
  initialUsd: 1040000,
  filledUsd: 1040000
}, { direction: 'bearish' }), 'xau 1 million sell, bearish');
const smallCall = api.speechText({
  kind: 'filled',
  order: {
    symbol: 'BTC',
    side: 'bid',
    exchange: 'Binance',
    market: 'Perpetual',
    price: 58000,
    initialUsd: 400000,
    filledUsd: 200000
  }
});
assert.strictEqual(api.readyLine({
  symbol: 'BTC',
  side: 'bid',
  initialUsd: 400000,
  filledUsd: 200000
}), '');

const earlier = new Date(2026, 11, 1, 7, 55).getTime();
const later = new Date(2026, 11, 1, 8, 16).getTime();
const earlierKey = api.eventKey({
  symbol: 'XAU', side: 'bid', exchange: 'Binance', price: 4310.2, initialUsd: 2100000, endMs: earlier
});
const laterKey = api.eventKey({
  symbol: 'XAU', side: 'bid', exchange: 'Binance', price: 4310.4, initialUsd: 2120000, endMs: later
});
assert.notStrictEqual(earlierKey, laterKey);
const twinA = api.eventKey({
  symbol: 'BTC', side: 'bid', exchange: 'Bitget', price: 58750, initialUsd: 8820000, endMs: earlier
});
const twinB = api.eventKey({
  symbol: 'BTC', side: 'bid', exchange: 'Bitget', price: 58750.4, initialUsd: 8824000, endMs: earlier
});
assert.strictEqual(twinA, twinB);
const goldBook = api.emptyState();
goldBook.startedAt = earlier;
goldBook.primed = true;
assert.strictEqual(api.ingest(goldBook, [order({
  id: 'xau-755',
  price: 4310.2,
  initialUsd: 2100000,
  filledUsd: 1800000,
  endMs: earlier
})], settings, earlier + 1000).length, 1);
const nextGold = api.ingest(goldBook, [order({
  id: 'xau-816',
  price: 4310.4,
  initialUsd: 2120000,
  filledUsd: 1900000,
  endMs: later
})], settings, later);
assert.strictEqual(nextGold.length, 1);
assert.strictEqual(nextGold[0].order.id, 'xau-816');
['XAG', 'BTC'].forEach(function (symbol) {
  var price = symbol === 'XAG' ? 31.22 : 58750.2;
  var nextPrice = symbol === 'XAG' ? 31.24 : 58750.6;
  var book = api.emptyState();
  book.startedAt = earlier;
  book.primed = true;
  assert.strictEqual(api.ingest(book, [order({
    id: symbol + '-first',
    symbol: symbol,
    price: price,
    initialUsd: 1800000,
    filledUsd: 1500000,
    endMs: earlier
  })], settings, earlier + 1000).length, 1);
  var again = api.ingest(book, [order({
    id: symbol + '-next',
    symbol: symbol,
    price: nextPrice,
    initialUsd: 1820000,
    filledUsd: 1600000,
    endMs: later
  })], settings, later);
  assert.strictEqual(again.length, 1, symbol);
  assert.strictEqual(again[0].order.symbol, symbol);
});

const frameNow = 9_000_000;
const frames = api.frameDirections([
  { at: frameNow - 2 * 60 * 1000, symbol: 'XAU', side: 'bid', kind: 'partial', filledUsd: 250000 },
  { at: frameNow - 12 * 60 * 1000, symbol: 'XAU', side: 'ask', kind: 'cancelled', filledUsd: 250000 }
], frameNow);
assert.strictEqual(frames['5m'], 'bid');
assert.strictEqual(frames['10m'], 'bid');
assert.strictEqual(frames['15m'], 'neutral');
assert.strictEqual(frames.current, 'bid');
const tied = api.frameDirections([
  { at: frameNow - 60 * 1000, symbol: 'XAG', side: 'bid', kind: 'open', filledUsd: 100000 },
  { at: frameNow - 60 * 1000, symbol: 'XAG', side: 'ask', kind: 'partial', filledUsd: 100000 }
], frameNow);
assert.strictEqual(tied['5m'], 'neutral');
assert.strictEqual(tied.current, 'neutral');
const spanFrames = api.frameDirections([
  { at: frameNow - 6 * 60 * 60 * 1000, symbol: 'XAU', side: 'ask', kind: 'filled', filledUsd: 100000 },
  { at: frameNow - 20 * 60 * 60 * 1000, symbol: 'XAU', side: 'bid', kind: 'filled', filledUsd: 500000 }
], frameNow);
assert.strictEqual(spanFrames['4h'], '');
assert.strictEqual(spanFrames['12h'], 'ask');
assert.strictEqual(spanFrames['24h'], 'bid');
const doubled = api.windowBook([
  { at: frameNow - 60 * 1000, symbol: 'BTC', side: 'bid', exchange: 'Binance', price: 91000, initialUsd: 2000000, kind: 'filled', filledUsd: 2000000, text: 'filled' },
  { at: frameNow - 60 * 1000, symbol: 'BTC', side: 'bid', exchange: 'Binance', price: 91000, initialUsd: 2000000, kind: 'filled', filledUsd: 2000000, text: '' },
  { at: frameNow - 60 * 1000, symbol: 'BTC', side: 'ask', exchange: 'Binance', price: 91100, initialUsd: 1500000, kind: 'filled', filledUsd: 1500000 }
], frameNow, 5 * 60 * 1000);
assert.strictEqual(doubled.bid, 2000000);
assert.strictEqual(doubled.ask, 1500000);

const partialRow = api.domOrders([{
  venue: 'Binance Perp',
  side: 'ask',
  priceText: '4,318.0',
  initialText: '$1.5M',
  remainingText: '$1.26M',
  filledText: '—',
  endedText: '12-01 09:05',
  statusText: 'Partial'
}], 'XAU', new Date(2026, 11, 1, 9, 8).getTime());
assert.strictEqual(partialRow.length, 1);
assert.strictEqual(partialRow[0].filledUsd, 240000);
assert.strictEqual(partialRow[0].status, 'partial');

assert.strictEqual(api.directionCallable('bid', 900000, 0), false);
assert.strictEqual(api.directionCallable('bid', 950000, 100000), true);
assert.strictEqual(api.directionCallable('ask', 2000000, 1200000), true);
assert.strictEqual(api.directionCallable('neutral', 2000000, 2000000), false);
const cancelledHeavy = api.frameDirections([
  { at: frameNow - 60 * 1000, symbol: 'XAU', side: 'ask', kind: 'cancelled', filledUsd: 1200000 },
  { at: frameNow - 60 * 1000, symbol: 'XAU', side: 'bid', kind: 'filled', filledUsd: 100000 }
], frameNow);
assert.strictEqual(cancelledHeavy['5m'], 'ask');
assert.strictEqual(cancelledHeavy.current, 'ask');
const btcIdea = api.tradeIdea('BTC', [
  { at: frameNow - 30 * 60 * 1000, symbol: 'BTC', side: 'bid', kind: 'filled', price: 90000, filledUsd: 2000000 },
  { at: frameNow - 20 * 60 * 1000, symbol: 'BTC', side: 'ask', kind: 'cancelled', price: 92000, filledUsd: 1000000 }
], frameNow, 91000);
assert.strictEqual(btcIdea.bias, 'bid');
assert.strictEqual(btcIdea.support, 90000);
assert.strictEqual(btcIdea.supportUsd, 2000000);
assert.strictEqual(btcIdea.resistance, 92000);
assert.strictEqual(btcIdea.resistanceUsd, 1000000);
assert.strictEqual(btcIdea.tp, 92000);
assert.strictEqual(btcIdea.tpRole, 'ask wall');
assert.strictEqual(btcIdea.slRole, 'under support');
assert.ok(btcIdea.correctLow < 90000 && btcIdea.correctHigh > 90000);
assert.ok(btcIdea.sl < btcIdea.correctLow);
const goldIdea = api.tradeIdea('XAU', [
  { at: frameNow - 10 * 60 * 1000, symbol: 'XAU', side: 'ask', kind: 'filled', price: 4322, filledUsd: 2000000 },
  { at: frameNow - 12 * 60 * 1000, symbol: 'XAU', side: 'bid', kind: 'filled', price: 4310, filledUsd: 1000000 }
], frameNow, 4318);
assert.strictEqual(goldIdea.bias, 'ask');
assert.strictEqual(goldIdea.resistance, 4322);
assert.strictEqual(goldIdea.support, 4310);
assert.strictEqual(goldIdea.tp, 4310);
assert.strictEqual(goldIdea.tpRole, 'bid wall');
assert.strictEqual(goldIdea.slRole, 'above resistance');
assert.ok(goldIdea.sl > goldIdea.correctHigh);
function book(bid, ask) { return { bid: bid, ask: ask }; }
const chase = api.psyche({
  frames: {
    '5m': book(2000000, 100000),
    '15m': book(2000000, 100000),
    '4h': book(100000, 5000000),
    '24h': book(200000, 8000000)
  },
  priceDir: 'up'
});
assert.ok(chase.line.indexOf('Price is rising') !== -1);
assert.ok(chase.line.indexOf('Bullish') !== -1);
assert.strictEqual(chase.invite, 'bid');
assert.strictEqual(chase.side, 'ask');
assert.strictEqual(chase.trap, true);
assert.ok(chase.signal.indexOf('Sell or wait') !== -1);
const dump = api.psyche({
  frames: {
    '5m': book(100000, 2000000),
    '24h': book(8000000, 200000)
  },
  priceDir: 'down'
});
assert.strictEqual(dump.invite, 'ask');
assert.strictEqual(dump.side, 'bid');
assert.strictEqual(dump.trap, true);
assert.ok(dump.signal.indexOf('Buy or wait') !== -1);
const withFlow = api.psyche({
  frames: {
    '5m': book(2000000, 100000),
    '24h': book(6000000, 1000000)
  },
  priceDir: 'up'
});
assert.strictEqual(withFlow.trap, false);
assert.strictEqual(withFlow.side, 'bid');
assert.ok(withFlow.signal.indexOf('Stay with the buy') !== -1);
const atAskWall = api.psyche({
  frames: {
    '5m': book(2000000, 100000),
    '24h': book(6000000, 1000000)
  },
  priceDir: 'up',
  price: 4320,
  plan: { support: 4200, resistance: 4322 }
});
assert.strictEqual(atAskWall.invite, 'bid');
assert.strictEqual(atAskWall.trap, true);
assert.strictEqual(atAskWall.side, 'ask');
assert.ok(atAskWall.signal.indexOf('Sell or wait') !== -1);
const atBidWall = api.psyche({
  frames: {
    '5m': book(100000, 2000000),
    '24h': book(1000000, 6000000)
  },
  priceDir: 'down',
  price: 4201,
  plan: { support: 4200, resistance: 4400 }
});
assert.strictEqual(atBidWall.invite, 'ask');
assert.strictEqual(atBidWall.trap, true);
assert.strictEqual(atBidWall.side, 'bid');
assert.ok(atBidWall.signal.indexOf('Buy or wait') !== -1);
const unconfirmed = api.psyche({
  frames: { '5m': book(2000000, 100000) },
  priceDir: 'up'
});
assert.strictEqual(unconfirmed.invite, 'bid');
assert.strictEqual(unconfirmed.trap, false);
assert.strictEqual(unconfirmed.side, '');
assert.ok(unconfirmed.signal.indexOf('do not confirm') !== -1);
assert.strictEqual(api.psyche({ frames: {} }).line, 'No psychological invitation yet.');
const priceFlip = api.psyche({
  frames: { '24h': book(6000000, 1000000) },
  priceDir: 'down'
});
assert.strictEqual(priceFlip.invite, 'ask');
assert.strictEqual(priceFlip.side, 'bid');
assert.strictEqual(priceFlip.trap, true);
const chaseAdvice = api.advise({
  frames: {
    '5m': book(2000000, 100000),
    '24h': book(200000, 8000000)
  },
  priceDir: 'up',
  plan: { support: 4310, resistance: 4330 }
});
assert.strictEqual(chaseAdvice.side, 'ask');
assert.ok(chaseAdvice.line.indexOf('Price is rising') !== -1);
assert.ok(chaseAdvice.line.indexOf('24h sellers are heavier') !== -1);
assert.ok(chaseAdvice.line.indexOf('Sell or wait') !== -1);
assert.ok(chaseAdvice.line.indexOf('Ask wall at 4,330.0') !== -1);
assert.strictEqual(api.directionSpeech({
  symbol: 'XAU',
  next: 'ask',
  because: '1 million sell in 5 minutes',
  at: new Date(2026, 11, 1, 15, 43).getTime(),
  price: 4318.2,
  bid: 0,
  ask: 1500000,
  frame: '5m'
}), 'xau bearish 15:43, 4318, buy 0, sell 1.5 million');
assert.strictEqual(api.readyLine({
  symbol: 'XAU',
  side: 'ask',
  price: 4318.2,
  initialUsd: 1040000,
  filledUsd: 1040000
}, { direction: 'bearish', at: new Date(2026, 11, 1, 15, 43).getTime() }), 'xau 1 million sell, bearish, 15:43, 4318');

const liveNow = 1_800_000_000_000;
const liveBook = [];
const liveOrder = {
  symbol: 'XAU', side: 'ask', exchange: 'Binance', price: 4318, initialUsd: 1500000, filledUsd: 200000, status: 'partial'
};
api.syncFills(liveBook, [liveOrder], liveNow);
assert.strictEqual(liveBook.length, 1);
assert.strictEqual(liveBook[0].at, liveNow);
assert.strictEqual(liveBook[0].kind, 'partial');
api.syncFills(liveBook, [Object.assign({}, liveOrder, { filledUsd: 260000 })], liveNow + 10000);
assert.strictEqual(liveBook.length, 1);
assert.strictEqual(liveBook[0].at, liveNow);
assert.strictEqual(liveBook[0].filledUsd, 260000);
api.syncFills(liveBook, [Object.assign({}, liveOrder, { filledUsd: 260000 })], liveNow + 20000);
assert.strictEqual(liveBook.length, 1);
assert.strictEqual(liveBook[0].at, liveNow);
assert.strictEqual(liveBook[0].filledUsd, 260000);
api.syncFills(liveBook, [Object.assign({}, liveOrder, { filledUsd: 300000 })], liveNow + 6 * 60 * 1000);
assert.strictEqual(liveBook.length, 2);
assert.strictEqual(liveBook[0].at, liveNow);
assert.strictEqual(liveBook[0].filledUsd, 260000);
assert.strictEqual(liveBook[1].at, liveNow + 6 * 60 * 1000);
assert.strictEqual(liveBook[1].filledUsd, 40000);
api.syncFills(liveBook, [Object.assign({}, liveOrder, {
  filledUsd: 300000,
  status: 'filled',
  endMs: liveNow + 6 * 60 * 1000 + 10000
})], liveNow + 6 * 60 * 1000 + 10000);
assert.strictEqual(liveBook.length, 2);
assert.strictEqual(liveBook[0].at, liveNow);
assert.strictEqual(liveBook[0].filledUsd, 260000);
assert.strictEqual(liveBook[1].at, liveNow + 6 * 60 * 1000);
assert.strictEqual(liveBook[1].filledUsd, 40000);
api.syncFills(liveBook, [{
  symbol: 'XAU', side: 'ask', exchange: 'Binance', price: 4318.4, initialUsd: 1500000,
  filledUsd: 180000, status: 'cancelled', endMs: liveNow + 21 * 60 * 1000
}], liveNow + 21 * 60 * 1000);
assert.strictEqual(liveBook.length, 3);
assert.strictEqual(liveBook[0].filledUsd, 260000);
assert.strictEqual(liveBook[0].at, liveNow);
assert.strictEqual(liveBook[2].filledUsd, 180000);
assert.strictEqual(liveBook[2].kind, 'cancelled');
assert.strictEqual(liveBook[2].at, liveNow + 21 * 60 * 1000);

const mixedNow = liveNow + 30 * 60 * 1000;
const mixed = [];
api.syncFills(mixed, [
  { symbol: 'XAU', side: 'bid', exchange: 'Binance', price: 4300, initialUsd: 1000000, filledUsd: 1000000, status: 'filled', endMs: mixedNow - 2 * 60 * 1000 },
  { symbol: 'XAU', side: 'ask', exchange: 'OKX', price: 4310, initialUsd: 500000, filledUsd: 200000, status: 'cancelled', endMs: mixedNow - 12 * 60 * 1000 },
  { symbol: 'XAU', side: 'bid', exchange: 'Bybit', price: 4290, initialUsd: 2000000, filledUsd: 400000, status: 'partial', endMs: mixedNow - 40 * 60 * 1000 }
], mixedNow);
assert.strictEqual(mixed.length, 3);
assert.strictEqual(mixed[0].filledUsd, 1000000);
assert.strictEqual(mixed[1].filledUsd, 200000);
assert.strictEqual(mixed[2].filledUsd, 400000);
api.syncFills(mixed, [
  { symbol: 'XAU', side: 'bid', exchange: 'Binance', price: 4300, initialUsd: 1000000, filledUsd: 1000000, status: 'filled', endMs: mixedNow - 2 * 60 * 1000 }
], mixedNow);
assert.strictEqual(mixed.length, 3);

const freshNow = 1_800_100_000_000;
const fresh = [];
api.syncFills(fresh, [
  { symbol: 'XAU', side: 'bid', exchange: 'Binance', price: 4300, initialUsd: 1000000, filledUsd: 500000, status: 'filled', endMs: freshNow - 8 * 60 * 1000 },
  { symbol: 'XAU', side: 'ask', exchange: 'OKX', price: 4310, initialUsd: 800000, filledUsd: 120000, status: 'partial' }
], freshNow);
assert.strictEqual(fresh.length, 2);
api.syncFills(fresh, [
  { symbol: 'XAU', side: 'ask', exchange: 'OKX', price: 4310, initialUsd: 800000, filledUsd: 150000, status: 'partial' }
], freshNow + 10000);
assert.strictEqual(fresh.length, 2);
assert.strictEqual(fresh[0].at, freshNow - 8 * 60 * 1000);
assert.strictEqual(fresh[0].filledUsd, 500000);
assert.strictEqual(fresh[1].at, freshNow);
assert.strictEqual(fresh[1].filledUsd, 150000);
function windowSum(rows, now, ms, side) {
  var total = 0;
  rows.forEach(function (row) {
    if (row.at >= now - ms && row.side === side) total += row.filledUsd;
  });
  return total;
}
assert.strictEqual(windowSum(fresh, freshNow + 10000, 5 * 60 * 1000, 'ask'), 150000);
assert.strictEqual(windowSum(fresh, freshNow + 10000, 5 * 60 * 1000, 'bid'), 0);
assert.strictEqual(windowSum(fresh, freshNow + 10000, 10 * 60 * 1000, 'bid'), 500000);
assert.strictEqual(windowSum(fresh, freshNow + 10000, 15 * 60 * 1000, 'bid'), 500000);
const aged = [];
api.syncFills(aged, [
  { symbol: 'XAG', side: 'bid', exchange: 'Binance', price: 31.2, initialUsd: 900000, filledUsd: 250000, status: 'partial', startMs: freshNow - 3 * 60 * 60 * 1000 },
  { symbol: 'XAG', side: 'ask', exchange: 'Binance', price: 31.8, initialUsd: 900000, filledUsd: 80000, status: 'filled', endMs: freshNow - 2 * 60 * 1000 }
], freshNow);
assert.strictEqual(windowSum(aged, freshNow, 5 * 60 * 1000, 'bid'), 0);
assert.strictEqual(windowSum(aged, freshNow, 5 * 60 * 1000, 'ask'), 80000);
assert.strictEqual(windowSum(aged, freshNow, 4 * 60 * 60 * 1000, 'bid'), 250000);
assert.strictEqual(windowSum(aged, freshNow, 2 * 60 * 60 * 1000, 'bid'), 0);

console.log('announce ok');
