var names = { XAU: 'Gold', XAG: 'Silver', BTC: 'Bitcoin' };

function money(amount) {
  var n = Number(amount) || 0;
  if (n >= 1e9) return '$' + (Math.round(n / 1e8) / 10) + 'B';
  if (n >= 1e6) return '$' + (Math.round(n / 1e5) / 10) + 'M';
  return '$' + Math.round(n);
}

function priceText(value) {
  var n = Number(value) || 0;
  if (!(n > 0)) return '';
  return n.toLocaleString(undefined, { maximumFractionDigits: n >= 100 ? 1 : 2 });
}

function clock(at) {
  var date = new Date(Number(at) || Date.now());
  function two(n) { return (n < 10 ? '0' : '') + n; }
  return two(date.getHours()) + ':' + two(date.getMinutes()) + ':' + two(date.getSeconds());
}

function paint(items) {
  var list = Array.isArray(items) ? items : [];
  if (!list.length) {
    window.close();
    return;
  }
  var item = list[0];
  var symbol = item.symbol || '';
  var side = item.side === 'ask' ? 'sell' : 'buy';
  document.getElementById('pair').textContent = symbol + (names[symbol] ? ' ' + names[symbol] : '');
  var amount = document.getElementById('amount');
  amount.className = 'amount ' + (item.side || '');
  amount.textContent = money(item.usd) + ' ' + side + ' filled';
  document.getElementById('time').textContent = 'Filled at ' + clock(item.at);
  var extra = [];
  var level = priceText(item.price);
  if (level) extra.push('Price ' + level);
  if (item.exchange) extra.push(item.exchange);
  document.getElementById('meta').textContent = extra.join(' · ');
  document.getElementById('more').textContent = list.length > 1 ? (list.length - 1) + ' more waiting' : '';
}

chrome.storage.session.get('millionNotes', function (data) {
  paint(data && data.millionNotes);
});

chrome.storage.onChanged.addListener(function (changes, area) {
  if (area !== 'session' || !changes.millionNotes) return;
  paint(changes.millionNotes.newValue || []);
});

document.getElementById('ok').addEventListener('click', function () {
  chrome.runtime.sendMessage({ source: 'large-order-noted', type: 'ack' });
});
