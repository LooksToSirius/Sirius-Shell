// Sirius Editorial — live-reload mínimo, sem custo parado.
// A Sirius Shell regenera color.ini/user.css e roda o refresh
// que atualiza colors.css/user.css dentro do xpui sem reiniciar o Spotify.
// fetch() é bloqueado no xpui, então o truque é recarregar os <link> do
// tema com cache-bust. Trocar a folha aplicada a cada poll forcava
// recalculo de estilo e repaint da interface inteira a cada 2,5 s mesmo
// sem nada ter mudado (renderer a 100% num nucleo fraco). Agora o poll
// carrega uma folha-sonda com media="print" (baixa e parseia, nao aplica
// na tela) e so troca a folha de verdade quando o conteudo difere.
(function () {
  if (window.__siriusLive) return;
  window.__siriusLive = true;
  var seen = {};
  function hash(text) {
    var h = 5381;
    for (var i = 0; i < text.length; i++)
      h = ((h << 5) + h + text.charCodeAt(i)) | 0;
    return h + ":" + text.length;
  }
  function sheetHash(link) {
    try {
      var rules = link.sheet && link.sheet.cssRules;
      if (!rules) return null;
      var text = "";
      for (var i = 0; i < rules.length; i++) text += rules[i].cssText;
      return hash(text);
    } catch (e) { return null; }
  }
  function current(name) {
    return document.querySelector(
      'link.userCSS[href^="' + name + '"]:not([media="print"])');
  }
  function swap(name) {
    var old = current(name);
    if (!old) return;
    var probe = document.createElement("link");
    probe.rel = "stylesheet";
    probe.className = "userCSS";
    probe.media = "print";
    probe.href = name + "?sirius=" + Date.now();
    probe.onload = function () {
      var h = sheetHash(probe);
      if (h !== null && h === seen[name]) { probe.remove(); return; }
      // Mudou (ou nao deu pra ler a sonda): aplica a sonda na tela.
      seen[name] = h;
      probe.removeAttribute("media");
      old.after(probe);
      // A folha velha sai no proximo quadro, sem flash sem tema.
      requestAnimationFrame(function () { old.remove(); });
    };
    probe.onerror = function () { probe.remove(); };
    document.head.appendChild(probe);
  }
  // Semeia com o que ja esta aplicado: o primeiro poll nao troca nada.
  ["colors.css", "user.css"].forEach(function (name) {
    var link = current(name);
    if (link) seen[name] = sheetHash(link);
  });
  setInterval(function () { swap("colors.css"); swap("user.css"); }, 2500);
})();
