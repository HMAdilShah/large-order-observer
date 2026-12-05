/*
 * Runs on the desk page only. A page without the desk marker is ignored.
 */
(function () {
  if (window.__cgDeskBridge) return;
  window.__cgDeskBridge = true;

  var port = null;
  var started = false;

  function connect() {
    if (port) return;
    try {
      port = chrome.runtime.connect({ name: 'desk' });
    } catch (err) {
      port = null;
      return;
    }
    port.onMessage.addListener(function (msg) {
      if (!msg || msg.source !== 'large-order-extension') return;
      window.postMessage(msg, window.location.origin);
    });
    port.onDisconnect.addListener(function () {
      port = null;
    });
  }

  function boot() {
    if (started) return true;
    var marker = document.querySelector('meta[name="large-order-observer"]');
    if (!marker || marker.content !== 'desk') return false;
    started = true;
    connect();
    window.addEventListener('message', onDeskMessage);
    return true;
  }

  function onDeskMessage(event) {
    if (event.source !== window || event.origin !== window.location.origin) return;
    var data = event.data;
    if (!data || data.source !== 'large-order-desk') return;
    if (data.type === 'ping') {
      window.postMessage({ source: 'large-order-extension', type: 'pong' }, window.location.origin);
    }
    if (!port) connect();
    if (!port) return;
    try {
      port.postMessage(data);
    } catch (err) {
      port = null;
    }
  }

  if (!boot()) document.addEventListener('DOMContentLoaded', boot);
})();
