'use strict';
const $ = (s, el = document) => el.querySelector(s), $$ = (s, el = document) => [...el.querySelectorAll(s)];
const reduzido = matchMedia('(prefers-reduced-motion: reduce)');
const LH = 34, PASSO = LH * 3;

/* Animadores: os mesmos de Sources/BetterMouseCore (FluidAnimator e ScrollAnimator). */
class Fluido {
  constructor(ataque, cauda) { this.a = ataque; this.c = cauda; this.alvo = this.meio = this.pos = 0; this.t = 0; this.ativo = false; }
  passo(px, t) {
    if (!this.ativo) { this.t = t; this.ativo = true; } else this.integra(t);
    const resto = this.alvo - this.pos;
    if (resto && (resto > 0) !== (px > 0)) this.alvo = this.meio = this.pos;
    this.alvo += px;
  }
  quadro(t) {
    if (!this.ativo) return this.pos;
    this.integra(t);
    if (Math.abs(this.alvo - this.pos) < .2 && Math.abs(this.alvo - this.meio) < .2) { this.pos = this.meio = this.alvo; this.ativo = false; }
    return this.pos;
  }
  integra(t) {
    let r = t - this.t; if (r <= 0) return; this.t = t; r = Math.min(r, 2000);
    while (r > 0) { const d = Math.min(r, 4); r -= d; this.meio += (this.alvo - this.meio) * (1 - Math.exp(-d / this.a)); this.pos += (this.meio - this.pos) * (1 - Math.exp(-d / this.c)); }
  }
}
/* Curva do Chromium no Windows: cubic-bezier(.42, y1, .58, 1), com a velocidade mantida entre passos. */
const bez = (s, a, b) => 3 * (1 - s) ** 2 * s * a + 3 * (1 - s) * s * s * b + s ** 3;
const der = (s, a, b) => 3 * (1 - s) ** 2 * a + 6 * (1 - s) * s * (b - a) + 3 * s * s * (1 - b);
const resolve = t => { let lo = 0, hi = 1; for (let i = 0; i < 30; i++) { const m = (lo + hi) / 2; bez(m, .42, .58) < t ? lo = m : hi = m; } return (lo + hi) / 2; };
const fator = d => Math.min(12, Math.max(6, 14 - Math.abs(d) / 60)) / 12;
class Windows {
  constructor(dur) { this.D = dur; this.pos = this.de = this.alvo = 0; this.y1 = 0; this.t0 = 0; this.d = 0; this.ativo = false; }
  valor(t) { const p = (t - this.t0) / this.d; return !(this.d > 0) || p >= 1 ? this.alvo : p <= 0 ? this.de : this.de + (this.alvo - this.de) * bez(resolve(p), this.y1, 1); }
  passo(px, t) {
    if (!this.ativo) { this.de = this.pos; this.alvo = this.pos + px; this.y1 = 0; this.t0 = t; this.d = this.D * fator(px); this.ativo = true; return; }
    const v0 = this.valor(t), s = resolve(Math.min(1, Math.max(0, (t - this.t0) / this.d))), dx = der(s, .42, .58);
    const vel = dx > 1e-9 ? der(s, this.y1, 1) / dx * (this.alvo - this.de) / this.d : 0;
    const alvo = this.alvo + px, delta = alvo - v0;
    let d = this.D * fator(delta);
    if (Math.abs(vel) > 1e-5 && delta / vel > 0) d = Math.min(d, delta / vel * 2.5);
    this.de = v0; this.alvo = alvo; this.t0 = t; this.d = Math.max(d, .01);
    this.y1 = Math.abs(delta) < .01 ? 0 : .42 * Math.max(-1000, Math.min(1000, vel * this.d / delta));
  }
  quadro(t) { if (!this.ativo) return this.pos; this.pos = this.valor(t); if (t - this.t0 >= this.d) { this.pos = this.alvo; this.ativo = false; } return this.pos; }
}
class Pulo { constructor() { this.pos = 0; this.ativo = false; } passo(px) { this.pos += px; } quadro() { return this.pos; } }
const ESTILOS = { smooth: () => new Fluido(30, 130), extra: () => new Fluido(40, 260), windows: () => new Windows(200), instant: () => new Pulo() };

/* Texto sem fim: as linhas se reciclam, então a lista nunca acaba. */
class Lista {
  constructor(el, visiveis, texto) {
    this.texto = texto; this.primeiro = null;
    this.trilho = document.createElement('div'); this.trilho.className = 'trilho';
    this.linhas = Array.from({ length: visiveis + 1 }, () => {
      const l = document.createElement('div'); l.className = 'linha';
      const n = document.createElement('i'), t = document.createElement('span'); l.append(n, t); this.trilho.append(l); return { l, n, t };
    });
    el.append(this.trilho); this.mostra(0);
  }
  mostra(px) {
    const i0 = Math.floor(px / LH);
    if (i0 !== this.primeiro) {
      this.primeiro = i0;
      this.linhas.forEach((x, k) => {
        const i = i0 + k, n = ((i % 900) + 900) % 900, tx = this.texto(n);
        x.n.textContent = n + 1; x.t.textContent = tx[0]; x.l.classList.toggle('forte', !!tx[1]);
      });
    }
    this.trilho.style.transform = `translateY(${-(px - i0 * LH)}px)`;
  }
}

/* 1. Palco: a mesma roda move as duas janelas. */
const FRASES = [['A roda do mouse', 1], ['Cada giro tem um clique'], ['que o seu dedo sente.'], ['A página deveria andar'], ['sempre o mesmo tanto,'], ['sem pular e sem fugir.'], ['Ler fica mais fácil', 1], ['quando o olho segue'], ['a linha que está lendo.'], ['Um salto seco faz você'], ['procurar a linha de novo.'], ['Devagar ou rápido', 1], ['Três giros calmos'], ['ou três giros com pressa'], ['levam ao mesmo lugar.']];
const palco = $('#palco');
(() => {
  const listas = $$('.texto', palco).map(el => new Lista(el, 7, n => FRASES[n % FRASES.length]));
  const telas = $$('.rastro', palco), dentes = $('.roda-dentes');
  let mac = 0, anim = ESTILOS.smooth(), base = 0, ultimo = -1e9, roda = new Fluido(10, 40);
  let hist = [[], []], bases = [0, 0], rodando = false, visivel = true, ultimoToque = -1e9, fimTraco = 0;

  const tela = telas.map(c => ({ c, x: c.getContext('2d'), w: 0, h: 0 }));
  const mede = () => tela.forEach(o => { const r = o.c.getBoundingClientRect(), d = Math.min(devicePixelRatio || 1, 2); o.w = r.width; o.h = r.height; o.c.width = r.width * d; o.c.height = r.height * d; o.x.setTransform(d, 0, 0, d, 0, 0); });
  new ResizeObserver(() => { mede(); acorda(); }).observe(telas[0]);

  function giro(dir) {
    const t = performance.now(), dt = t - ultimo; ultimo = t;
    mac += dir * LH * (dt > 320 ? 1 : dt > 170 ? 2 : dt > 90 ? 5 : 8);   // aceleração do macOS, simplificada
    anim.passo(dir * PASSO, t); roda.passo(dir * 20, t);
    if (reduzido.matches) { fimTraco = t; }
    acorda();
  }
  function acorda() { if (!rodando && visivel) { rodando = true; requestAnimationFrame(quadro); } }
  const JANELA = 2600;
  function desenha(k, t) {
    const { x, w, h } = tela[k], H = hist[k]; if (!w) return;
    x.clearRect(0, 0, w, h); if (H.length < 2) return;
    x.beginPath();
    H.forEach(([tt, p], i) => { const px = w - 14 - (t - tt) / JANELA * w, py = h / 2 + (p - bases[k]) * .13; i ? x.lineTo(px, py) : x.moveTo(px, py); });
    x.strokeStyle = k ? '#00855f' : '#b4432f'; x.lineWidth = 3; x.lineJoin = x.lineCap = 'round'; x.stroke();
    const p = H[H.length - 1][1]; x.beginPath(); x.arc(w - 14, h / 2 + (p - bases[k]) * .13, 5, 0, 7); x.fillStyle = x.strokeStyle; x.fill();
  }
  let antes = 0;
  function quadro(t0) {
    const t = performance.now(), dt = Math.min(64, t0 - antes || 16); antes = t0;
    const pos = [mac, base + anim.quadro(t)];
    pos.forEach((p, k) => {
      listas[k].mostra(p);
      const H = hist[k], u = H[H.length - 1];
      if (u && p !== u[1] && (k === 0 || anim instanceof Pulo)) H.push([t - .1, u[1]]);
      H.push([t, p]); while (H.length && t - H[0][0] > JANELA + 200) H.shift();
      bases[k] += (p - bases[k]) * (1 - Math.exp(-dt / 420));
      if (!reduzido.matches) desenha(k, t);
    });
    dentes.style.transform = `translateY(${roda.quadro(t) % 10}px)`;
    const quieto = !anim.ativo && !roda.ativo && t - ultimo > JANELA && pos.every((p, k) => Math.abs(p - bases[k]) < .5);
    if (quieto || !visivel) { rodando = false; hist = [[], []]; } else requestAnimationFrame(quadro);
  }

  /* Demonstração automática: giros calmos, depois rápidos. Para quando a pessoa mexe. */
  const ROTEIRO = [[900, 1], [1100, 1], [1100, 1], [2000, 1], [130, 1], [80, 1], [80, 1], [2600, -1], [700, -1], [700, -1], [1500, -1], [80, -1], [80, -1], [80, -1]];
  let ri = 0, timer = 0, pausado = false;
  const pausar = $('#pausar');
  const pausa = on => { pausado = on; pausar.textContent = on ? 'Continuar' : 'Pausar'; agenda(); };
  pausar.addEventListener('click', () => pausa(!pausado));
  if (reduzido.matches) pausar.hidden = true;
  function agenda() {
    clearTimeout(timer);
    if (pausado || reduzido.matches || !visivel || document.hidden) return;
    const [espera, dir] = ROTEIRO[ri % ROTEIRO.length];
    timer = setTimeout(() => {
      if (performance.now() - ultimoToque > 12000) { giro(dir); ri++; }
      agenda();
    }, espera + (ri % ROTEIRO.length === 0 ? 1200 : 0));
  }
  new IntersectionObserver(([e]) => { visivel = e.isIntersecting; if (visivel) { agenda(); acorda(); } else clearTimeout(timer); }, { threshold: .15 }).observe(palco);
  document.addEventListener('visibilitychange', agenda);

  const manual = dir => { ultimoToque = performance.now(); giro(dir); };
  $$('.girar').forEach(b => b.addEventListener('click', () => manual(+b.dataset.dir)));
  $$('input[name=estilo]').forEach(r => r.addEventListener('change', () => {
    base = Math.round((base + anim.quadro(performance.now())) / LH) * LH; anim = ESTILOS[r.value]();
    ultimoToque = performance.now(); giro(1);
  }));

  /* Roda de verdade: só depois do botão, para nunca prender a rolagem da página. */
  const testar = $('#testar');
  const modo = on => { palco.classList.toggle('ativo', on); testar.setAttribute('aria-pressed', on); testar.textContent = on ? 'Role sobre as janelas (Esc sai)' : 'Testar com a minha roda'; };
  let ligado = false, entrou = false, ac = 0, ultEv = 0;
  testar.addEventListener('click', () => { ligado = !ligado; entrou = false; modo(ligado); });
  addEventListener('keydown', e => { if (e.key === 'Escape' && ligado) { ligado = false; modo(false); } });
  palco.addEventListener('pointerenter', () => { entrou = true; });
  palco.addEventListener('pointerleave', () => { if (ligado && entrou) { ligado = false; modo(false); } });
  palco.addEventListener('wheel', e => {
    if (!ligado || e.ctrlKey || Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
    e.preventDefault();
    const t = performance.now(), dir = Math.sign(e.deltaY); if (!dir) return;
    // Pausa entre eventos = um passo da roda. Eventos seguidos = rolagem já suavizada: um passo a cada 100 px.
    if (t - ultEv > 60 || dir !== Math.sign(ac)) { ac = dir * .01; manual(dir); } else { ac += e.deltaY; if (Math.abs(ac) >= 100) { ac = dir * .01; manual(dir); } }
    ultEv = t;
  }, { passive: false });
})();

/* 2. Conversa: rola, clica, e só uma das duas volta. */
(() => {
  const MSGS = [['Bom dia!'], ['Chegou a planta nova?', 1], ['Chegou hoje cedo.'], ['Manda a foto', 1], ['Está na sala.'], ['Ficou bonita perto da janela', 1], ['Pega sol de manhã.'], ['Precisa de água todo dia?', 1], ['Só duas vezes por semana.'], ['Combinado', 1], ['O endereço é o mesmo?'], ['É sim, pode vir', 1], ['Levo o bolo.'], ['Perfeito!', 1]];
  const ALVO = 8, DESLOC = 372, casos = $$('.conversa').map(el => {
    const m = $('.mensagens', el);
    MSGS.forEach(([t, eu]) => { const d = document.createElement('div'); d.className = 'msg' + (eu ? ' eu' : ''); d.textContent = t; m.append(d); });
    return { el, m, p: $('.ponteiro', el), v: $('.veredito', el), alvo: m.children[ALVO], volta: el.dataset.caso === 'volta' };
  });
  let rodada = 0;
  const espera = ms => new Promise(r => setTimeout(r, ms));
  function fim() { casos.forEach(c => { const d = c.volta ? 0 : DESLOC; c.m.style.transform = `translateY(${-d}px)`; c.alvo.classList.toggle('marcada', !c.volta); c.v.classList.add('mostra'); posiciona(c); }); }
  const posiciona = c => { c.p.style.transform = `translate(90px,${c.alvo.offsetTop - DESLOC + 26}px)`; };
  async function roda() {
    const eu = ++rodada, vivo = () => eu === rodada;
    if (reduzido.matches) { fim(); return; }
    casos.forEach(c => { c.m.getAnimations().forEach(a => a.cancel()); c.p.getAnimations().forEach(a => a.cancel()); c.m.style.transform = ''; c.alvo.classList.remove('marcada'); c.v.classList.remove('mostra'); c.p.style.transform = 'translate(150px,290px)'; });
    await espera(500); if (!vivo()) return;
    await Promise.all(casos.map(c => c.m.animate([{ transform: 'none' }, { transform: `translateY(${-DESLOC}px)` }], { duration: 1500, easing: 'cubic-bezier(.23,1,.32,1)', fill: 'forwards' }).finished)).catch(() => {});
    if (!vivo()) return;
    await Promise.all(casos.map(c => c.p.animate([{ transform: 'translate(150px,290px)' }, { transform: `translate(90px,${c.alvo.offsetTop - DESLOC + 26}px)` }], { duration: 550, easing: 'cubic-bezier(.77,0,.175,1)', fill: 'forwards' }).finished)).catch(() => {});
    if (!vivo()) return;
    casos.forEach(c => {
      posiciona(c); c.p.getAnimations().forEach(a => a.cancel());
      const y = `translate(90px,${c.alvo.offsetTop - DESLOC + 26}px)`;
      c.p.animate([{ transform: y }, { transform: y + ' scale(.8)' }, { transform: y }], { duration: 200, easing: 'ease-out' });
      if (!c.volta) c.alvo.classList.add('marcada');
    });
    await espera(110); if (!vivo()) return;
    const v = casos.find(c => c.volta);
    v.m.animate([{ transform: `translateY(${-DESLOC}px)` }, { transform: 'none' }], { duration: 420, easing: 'cubic-bezier(.23,1,.32,1)', fill: 'forwards' });
    await espera(420); if (!vivo()) return;
    casos.forEach(c => c.v.classList.add('mostra'));
  }
  $('#repetir').addEventListener('click', roda);
  const io = new IntersectionObserver(([e]) => { if (e.isIntersecting) { io.disconnect(); roda(); } }, { threshold: .45 });
  io.observe($('#conversas'));
})();

/* 3. Mesma distância em três apps. */
(() => {
  const DADOS = {
    web: ['Receita de pão', 'Farinha e água', 'Fermento natural', 'Sal e azeite', 'Sove por 10 min', 'Deixe crescer', 'Forno bem quente', 'Espere esfriar'],
    arq: ['Fotos', 'Documentos', 'Contrato.pdf', 'Música', 'Notas.txt', 'Viagem', 'Recibos', 'Planilha.xlsx'],
    term: ['$ git status', 'On branch main', '$ swift build', 'Compiling…', 'Build complete!', '$ swift test', 'passed', '$ ls'],
  };
  const apps = $$('.app').map(el => ({ lista: new Lista($('.app-tela', el), 8, n => [DADOS[el.dataset.app][n % 8]]), term: el.dataset.app === 'term' }));
  let anim = new Fluido(30, 130), vivo = false, n = 0;
  const pinta = p => apps.forEach(a => a.lista.mostra(a.term ? Math.round(p / LH) * LH : p));
  function quadro() { const p = anim.quadro(performance.now()); pinta(p); if (anim.ativo) requestAnimationFrame(quadro); else vivo = false; }
  $('#passo').addEventListener('click', () => {
    if (reduzido.matches) { pinta(++n * PASSO); return; }
    anim.passo(PASSO, performance.now()); if (!vivo) { vivo = true; requestAnimationFrame(quadro); }
  });
})();

/* 4. Abas dos ajustes. */
(() => {
  const abas = $$('[role=tab]'), fotos = $$('.fotos img'), painel = $('#foto');
  const escolhe = (a, foco) => {
    abas.forEach(b => { const on = b === a; b.setAttribute('aria-selected', on); b.tabIndex = on ? 0 : -1; });
    fotos.forEach(f => f.classList.toggle('ativa', f.dataset.img === a.dataset.img));
    painel.setAttribute('aria-labelledby', a.id); if (foco) a.focus();
  };
  abas.forEach((a, i) => {
    a.addEventListener('click', () => escolhe(a));
    a.addEventListener('keydown', e => {
      const d = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key];
      if (d) { e.preventDefault(); escolhe(abas[(i + d + abas.length) % abas.length], true); }
    });
  });
})();
