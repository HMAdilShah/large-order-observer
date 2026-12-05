chrome.runtime.onMessage.addListener(function (msg, sender, sendResponse) {
  if (!msg || msg.target !== 'offscreen') return;
  var volume = Math.max(0, Math.min(1, Number(msg.volume)));
  if (!Number.isFinite(volume)) volume = 1;
  if (!(volume > 0)) {
    sendResponse({ ok: true });
    return;
  }
  if (msg.type === 'beep') {
    try {
      var ms = Number(msg.ms);
      if (!Number.isFinite(ms) || ms < 120) ms = 200;
      if (ms > 3000) ms = 3000;
      var seconds = ms / 1000;
      var audio = new AudioContext();
      var oscillator = audio.createOscillator();
      var gain = audio.createGain();
      oscillator.type = 'sine';
      oscillator.frequency.value = 660;
      gain.gain.setValueAtTime(0.05 * volume, audio.currentTime);
      gain.gain.setValueAtTime(0.05 * volume, audio.currentTime + Math.max(0.05, seconds - 0.2));
      gain.gain.exponentialRampToValueAtTime(0.001, audio.currentTime + seconds);
      oscillator.connect(gain);
      gain.connect(audio.destination);
      oscillator.start();
      setTimeout(function () {
        try { oscillator.stop(); } catch (err) {}
        audio.close();
        sendResponse({ ok: true });
      }, ms + 40);
    } catch (err) {
      sendResponse({ ok: false });
    }
    return true;
  }
  if (msg.type === 'speak') {
    var utter = new SpeechSynthesisUtterance(String(msg.text || ''));
    utter.volume = volume;
    utter.lang = 'en-US';
    utter.onend = function () { sendResponse({ ok: true }); };
    utter.onerror = function () { sendResponse({ ok: false }); };
    speechSynthesis.speak(utter);
    return true;
  }
});
