// Sirius Editorial — live-reload mínimo.
// A Sirius Shell regenera color.ini/user.css e roda `spicetify refresh -n`,
// que atualiza colors.css/user.css dentro do xpui sem reiniciar o Spotify.
// fetch() é bloqueado no xpui, então o truque é recarregar os <link> do
// tema com cache-bust: o navegador troca a folha quando a nova carrega,
// sem reload da interface e sem interromper a música. Arquivo local,
// intervalo curto, custo desprezível.
(function () {
  if (window.__siriusLive) return;
  window.__siriusLive = true;
  function swap(name) {
    var old = document.querySelector(
      'link.userCSS[href^="' + name + '"]');
    if (!old) return;
    var link = document.createElement("link");
    link.rel = "stylesheet";
    link.className = "userCSS";
    link.href = name + "?sirius=" + Date.now();
    link.onload = function () { old.remove(); };
    link.onerror = function () { link.remove(); };
    old.after(link);
  }
  setInterval(function () { swap("colors.css"); swap("user.css"); }, 2500);
})();
