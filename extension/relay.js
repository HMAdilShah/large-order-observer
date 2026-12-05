/*
 * Isolated-world relay. The page hook cannot call chrome.runtime, so it
 * posts readings on the window and this script forwards them to the extension.
 * A port stays open so readings still arrive while this tab is in the background.
 */
(function () {
  function keepAlive() {
    var port;
    try {
      port = chrome.runtime.connect({ name: 'watch' });
    } catch (err) {
      return;
    }
    port.onDisconnect.addListener(function () {
      setTimeout(keepAlive, 1000);
    });
  }
  keepAlive();

  window.addEventListener('message', function (event) {
    if (event.source !== window) return;
    var data = event.data;
    if (!data || data.source !== 'cg-observer' || !data.message) return;
    try {
      chrome.runtime.sendMessage({
        source: 'large-order-extension',
        type: 'observer',
        message: data.message
      });
    } catch (err) {}
  });

  chrome.runtime.onMessage.addListener(function (msg) {
    if (!msg || msg.source !== 'large-order-extension') return;
    if (msg.type !== 'rescan' && msg.type !== 'tick' && msg.type !== 'wallet' && msg.type !== 'pause' && msg.type !== 'resume' && msg.type !== 'quiet' && msg.type !== 'live' && msg.type !== 'off') return;
    window.postMessage({
      source: 'cg-observer-control',
      type: msg.type,
      ms: msg.ms,
      address: msg.address || ''
    }, window.location.origin);
  });
})();
