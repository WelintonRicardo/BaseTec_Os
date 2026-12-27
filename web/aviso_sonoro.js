/* Aviso sonoro de OS do BaseTec OS (navegador).
   - Som gerado na hora (sem arquivo de áudio).
   - Notificação do navegador quando a aba está em segundo plano.
   - Título da aba mostra "(n)" enquanto houver novidades não vistas. */
(function () {
  var CHAVE = 'basetec_aviso_ligado';
  var ctx = null;
  var pendentes = 0;
  var tituloBase = null;

  function ligado() {
    try { return localStorage.getItem(CHAVE) !== '0'; } catch (e) { return true; }
  }

  function contexto() {
    if (!ctx) {
      var C = window.AudioContext || window.webkitAudioContext;
      if (!C) return null;
      ctx = new C();
    }
    return ctx;
  }

  // O navegador só libera o som depois de um clique/toque do usuário.
  function liberar() {
    var c = contexto();
    if (c && c.state === 'suspended') {
      var p = c.resume();
      if (p && p.catch) p.catch(function () {});
    }
  }
  ['pointerdown', 'keydown', 'touchstart', 'click'].forEach(function (ev) {
    window.addEventListener(ev, liberar, { capture: true, passive: true });
  });

  function liberado() {
    return !!ctx && ctx.state === 'running';
  }

  // Ajustes do usuário (a tela Avisos sonoros envia pelo configurar()).
  var cfg = { volume: 0.7, urgente: 1.0, tom: 1.0, repetir: true, intervalo: 8 };
  var saida = null;

  function destino(c) {
    if (!saida) {
      try {
        // Compressor: deixa o aviso forte sem estourar o alto-falante.
        saida = c.createDynamicsCompressor();
        saida.threshold.value = -14;
        saida.knee.value = 20;
        saida.ratio.value = 6;
        saida.attack.value = 0.003;
        saida.release.value = 0.2;
        saida.connect(c.destination);
      } catch (e) {
        saida = c.destination;
      }
    }
    return saida;
  }

  function nota(c, freq, t0, dur, vol, tipo) {
    var o = c.createOscillator();
    var g = c.createGain();
    o.type = tipo || 'sine';
    o.frequency.value = freq * cfg.tom;
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(Math.max(vol, 0.001), t0 + 0.02);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    o.connect(g);
    g.connect(destino(c));
    o.start(t0);
    o.stop(t0 + dur + 0.05);
  }

  function ehUrgente(tipo) {
    return tipo === 'cancelada' || tipo === 'excluida' || tipo === 'fim_almoco';
  }

  function som(tipo) {
    var c = contexto();
    if (!c || c.state !== 'running') return false;
    var t = c.currentTime + 0.03;
    var urgente = ehUrgente(tipo);
    // Comuns: até 60% do volume. Urgentes (cancelar/excluir): até 100%.
    var v = urgente ? Math.min(1, cfg.urgente) : 0.6 * cfg.volume;
    // Fim do almoço: SEMPRE no volume máximo, independente do ajuste do usuário.
    if (tipo === 'fim_almoco') v = 1;
    var onda = 'sine';
    var dur = 0.32;
    var seq = [];
    var i;

    if (tipo === 'nova') {
      seq = [[880, 0], [1175, 0.2], [1568, 0.4], [880, 1.0], [1175, 1.2], [1568, 1.4]];
    } else if (tipo === 'concluida') {
      seq = [[784, 0], [988, 0.18], [1318, 0.36]];
    } else if (tipo === 'reagendada') {
      seq = [[784, 0], [659, 0.2], [784, 0.4], [988, 0.62]];
      onda = 'triangle';
    } else if (tipo === 'alerta') {
      seq = [[523, 0], [392, 0.22], [523, 0.6], [392, 0.82]];
      onda = 'triangle';
    } else if (tipo === 'fim_almoco') {
      // Alarme forte: três toques agudos subindo, duas rodadas.
      onda = 'square';
      dur = 0.34;
      [0, 1.3].forEach(function (base) {
        seq.push([784, base], [988, base + 0.4], [1318, base + 0.8]);
      });
    } else if (tipo === 'almoco') {
      // Base: dois toques suaves (aviso de que o técnico foi almoçar).
      seq = [[659, 0], [523, 0.25], [659, 0.6], [523, 0.85]];
      onda = 'triangle';
    } else if (tipo === 'cancelada') {
      // Sirene: dois tons alternados, duas rodadas.
      onda = 'square';
      dur = 0.26;
      for (i = 0; i < 12; i++) {
        seq.push([i % 2 ? 740 : 988, i * 0.28 + (i >= 6 ? 0.25 : 0)]);
      }
    } else if (tipo === 'excluida') {
      // Queda grave e áspera, seguida de um zumbido longo. Duas vezes.
      onda = 'sawtooth';
      dur = 0.3;
      [0, 2.2].forEach(function (base) {
        seq.push([660, base], [494, base + 0.3], [370, base + 0.6], [277, base + 0.9]);
        seq.push([196, base + 1.3]);
      });
    } else {
      seq = [[1046, 0], [1318, 0.2], [1046, 0.6], [1318, 0.8]];
    }

    seq.forEach(function (n) {
      var d = (tipo === 'excluida' && n[0] === 196) ? 0.7 : dur;
      nota(c, n[0], t + n[1], d, v, onda);
    });
    return true;
  }

  function emSegundoPlano() {
    return document.hidden || !document.hasFocus();
  }

  function notificar(titulo, corpo) {
    try {
      if (!('Notification' in window) || Notification.permission !== 'granted') return;
      if (!emSegundoPlano()) return;
      var n = new Notification(titulo, {
        body: corpo,
        icon: 'icons/Icon-192.png',
        tag: 'basetec-os-aviso',
        renotify: true,
        silent: true
      });
      n.onclick = function () { window.focus(); n.close(); };
      setTimeout(function () { try { n.close(); } catch (e) {} }, 12000);
    } catch (e) {}
  }

  function marcarTitulo() {
    if (!emSegundoPlano()) return;
    if (tituloBase === null) tituloBase = document.title;
    pendentes++;
    document.title = '(' + pendentes + ') Novidade em OS · BaseTec OS';
  }

  function limparTitulo() {
    if (tituloBase !== null) {
      document.title = tituloBase;
      tituloBase = null;
      pendentes = 0;
    }
  }
  document.addEventListener('visibilitychange', function () {
    if (!document.hidden) limparTitulo();
  });
  window.addEventListener('focus', limparTitulo);

  // Repete o som enquanto houver aviso não visto (até alguém tocar no aviso).
  var repeticao = null;
  function repetir(ligar, tipo) {
    if (repeticao) { clearInterval(repeticao); repeticao = null; }
    if (ligar && ligado() && cfg.repetir) {
      // Os urgentes duram ~4 s: nunca repete antes de 6 s.
      var seg = Math.max(ehUrgente(tipo) ? 6 : 3, cfg.intervalo);
      repeticao = setInterval(function () {
        if (!ligado()) { clearInterval(repeticao); repeticao = null; return; }
        som(tipo || 'status');
      }, seg * 1000);
    }
  }

  // ---------------------------------------------------------------
  // Notificações push (funcionam com o app fechado)
  // ---------------------------------------------------------------
  function chaveParaBytes(b64) {
    var pad = '='.repeat((4 - (b64.length % 4)) % 4);
    var base = (b64 + pad).replace(/-/g, '+').replace(/_/g, '/');
    var bruto = atob(base);
    var saida = new Uint8Array(bruto.length);
    for (var i = 0; i < bruto.length; i++) saida[i] = bruto.charCodeAt(i);
    return saida;
  }

  function pushSuportado() {
    return ('serviceWorker' in navigator) && ('PushManager' in window) &&
      ('Notification' in window);
  }

  function esperarAtivo(reg) {
    return new Promise(function (resolve) {
      if (reg.active) return resolve(reg);
      var sw = reg.installing || reg.waiting;
      if (!sw) return resolve(reg);
      sw.addEventListener('statechange', function () {
        if (sw.state === 'activated') resolve(reg);
      });
    });
  }

  function escopoPush() {
    return new URL('push/', document.baseURI).href;
  }

  window.basetecPush = {
    suportado: pushSuportado,
    // Devolve o JSON da inscrição (ou null se não foi possível).
    inscrever: async function (chave) {
      try {
        if (!pushSuportado() || !chave) return null;

        if (Notification.permission === 'default') {
          await Notification.requestPermission();
        }
        if (Notification.permission !== 'granted') return null;

        var reg = await navigator.serviceWorker.register(
          new URL('push/sw.js', document.baseURI).href,
          { scope: escopoPush() }
        );
        reg = await esperarAtivo(reg);

        var sub = await reg.pushManager.getSubscription();
        if (!sub) {
          try {
            sub = await reg.pushManager.subscribe({
              userVisibleOnly: true,
              applicationServerKey: chaveParaBytes(chave)
            });
          } catch (e) {
            // Chave mudou: refaz a inscrição.
            var velha = await reg.pushManager.getSubscription();
            if (velha) await velha.unsubscribe();
            sub = await reg.pushManager.subscribe({
              userVisibleOnly: true,
              applicationServerKey: chaveParaBytes(chave)
            });
          }
        }
        return JSON.stringify(sub.toJSON());
      } catch (e) {
        console.log('PUSH: não foi possível inscrever', e);
        return null;
      }
    },
    // Cancela neste aparelho; devolve o endpoint cancelado (ou null).
    cancelar: async function () {
      try {
        if (!pushSuportado()) return null;
        var reg = await navigator.serviceWorker.getRegistration(escopoPush());
        if (!reg) return null;
        var sub = await reg.pushManager.getSubscription();
        if (!sub) return null;
        var endpoint = sub.endpoint;
        await sub.unsubscribe();
        return endpoint;
      } catch (e) {
        return null;
      }
    }
  };

  window.basetecAviso = {
    repetir: repetir,
    alertar: function (tipo, titulo, corpo) {
      if (!ligado()) return false;
      var tocou = som(tipo);
      notificar(titulo, corpo);
      marcarTitulo();
      return tocou;
    },
    ligado: ligado,
    definirLigado: function (v) {
      try { localStorage.setItem(CHAVE, v ? '1' : '0'); } catch (e) {}
      if (v) liberar();
    },
    liberado: liberado,
    // volume/urgente: 0 a 1 · tom: 0.7 a 1.5 · intervalo em segundos
    configurar: function (volume, urgente, tom, repetirSom, intervalo) {
      cfg.volume = Math.min(1, Math.max(0.05, volume));
      cfg.urgente = Math.min(1, Math.max(0.3, urgente));
      cfg.tom = Math.min(1.6, Math.max(0.6, tom));
      cfg.repetir = !!repetirSom;
      cfg.intervalo = Math.min(120, Math.max(3, intervalo));
    },
    // Toca só o som (teste na tela de configuração).
    tocar: function (tipo) {
      liberar();
      var c = contexto();
      if (!c) return false;
      if (c.state === 'running') return som(tipo);
      setTimeout(function () { som(tipo); }, 250);
      return true;
    },
    // Guarda/lê texto no aparelho (ajustes e histórico de cada usuário).
    ler: function (chave) {
      try { return localStorage.getItem(chave); } catch (e) { return null; }
    },
    guardar: function (chave, valor) {
      try { localStorage.setItem(chave, valor); } catch (e) {}
    },
    permissao: function () {
      return ('Notification' in window) ? Notification.permission : 'indisponivel';
    },
    // Chamar dentro de um clique: libera o som, pede permissão e toca um teste.
    ativar: function () {
      liberar();
      try {
        if ('Notification' in window && Notification.permission === 'default') {
          Notification.requestPermission();
        }
      } catch (e) {}
      setTimeout(function () { som('status'); }, 150);
    }
  };
})();
