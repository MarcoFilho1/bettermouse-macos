'use strict';
const $ = (s, el = document) => el.querySelector(s), $$ = (s, el = document) => [...el.querySelectorAll(s)];
const reduzido = matchMedia('(prefers-reduced-motion: reduce)');
/* Idioma: o HTML é em português; o inglês vem de en.js, pela frase. */
let idioma = 'pt';
try {
  const pedido = new URLSearchParams(location.search).get('lang') || localStorage.getItem('idioma');
  idioma = pedido ? (pedido.startsWith('en') ? 'en' : 'pt') : (navigator.language || 'pt').startsWith('pt') ? 'pt' : 'en';
} catch { /* sem armazenamento: fica em português */ }
const T = s => idioma === 'en' ? (window.EN?.[s] ?? s) : s;
const limpa = s => s.replace(/\s+/g, ' ').trim();
const aoTrocar = [];
const fixos = [], atributos = [];
const EN0 = window.EN || {}, chaveDe = new Map(Object.keys(EN0).map(k => [limpa(k), k]));
$$('body *').forEach(e => {
  if (e.closest('svg, pre, script, .idiomas')) return;
  const k = chaveDe.get(limpa(e.innerHTML).replace(/&amp;/g, '&'));
  if (k && !fixos.some(f => f[0].contains(e))) fixos.push([e, k]);
  else [...e.childNodes].forEach(n => { if (n.nodeType === 3) { const c = chaveDe.get(limpa(n.data)); if (c && !fixos.some(f => f[0].contains(e))) fixos.push([n, c]); } });
});
$$('[aria-label], [alt]').forEach(e => ['aria-label', 'alt'].forEach(a => { const v = e.getAttribute(a); if (v && EN0[v]) atributos.push([e, a, v]); }));
const TITULO = document.title, META = $('meta[name=description]'), DESCR = META.content;
function aplica() {
  document.documentElement.lang = idioma === 'en' ? 'en' : 'pt-BR';
  document.title = T(TITULO); META.content = T(DESCR);
  fixos.forEach(([n, k]) => { if (n.nodeType === 3) n.data = T(k); else if (n.matches('[data-revela]')) { n.dataset.frase = T(k); n.textContent = T(k); } else n.innerHTML = T(k); });
  atributos.forEach(([e, a, v]) => e.setAttribute(a, T(v)));
  $$('[data-idioma]').forEach(b => b.setAttribute('aria-pressed', b.dataset.idioma === idioma));
  aoTrocar.forEach(f => f());
}
if (idioma === 'en') aplica();
$$('[data-idioma]').forEach(b => b.addEventListener('click', () => {
  if (b.dataset.idioma === idioma) return;
  idioma = b.dataset.idioma;
  try { localStorage.setItem('idioma', idioma); const u = new URL(location); u.searchParams.delete('lang'); history.replaceState(null, '', u); } catch { /* segue sem guardar */ }
  if (document.startViewTransition && !reduzido.matches) document.startViewTransition(aplica); else aplica();
}));

const aoVer = (el, f, t = .4) => { const io = new IntersectionObserver(([e]) => { if (e.isIntersecting) { io.disconnect(); f(); } }, { threshold: t }); io.observe(el); };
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
    el.append(this.trilho); this.px = 0; this.mostra(0);
    aoTrocar.push(() => { this.primeiro = null; this.mostra(this.px); });
  }
  mostra(px) {
    this.px = px;
    const i0 = Math.floor(px / LH);
    if (i0 !== this.primeiro) {
      this.primeiro = i0;
      this.linhas.forEach((x, k) => {
        const i = i0 + k, n = ((i % 900) + 900) % 900, tx = this.texto(n);
        x.n.textContent = n + 1; x.t.textContent = T(tx[0]); x.l.classList.toggle('forte', !!tx[1]);
      });
    }
    this.trilho.style.transform = `translateY(${-(px - i0 * LH)}px)`;
  }
}

/* 1. Palco: a mesma roda move as duas janelas. */
const FRASES = [['O scroll do mouse', 1], ['Cada giro tem um clique'], ['que o seu dedo sente.'], ['A página deveria andar'], ['sempre o mesmo tanto,'], ['sem pular e sem fugir.'], ['Ler fica mais fácil', 1], ['quando o olho segue'], ['a linha que está lendo.'], ['Um salto seco faz você'], ['procurar a linha de novo.'], ['Devagar ou rápido', 1], ['Três giros calmos'], ['ou três giros com pressa'], ['levam ao mesmo lugar.']];
const palco = $('#palco');
(() => {
  const listas = $$('.texto', palco).map(el => new Lista(el, 6, n => FRASES[n % FRASES.length]));
  const telas = $$('.rastro', palco), dentes = $('#dentes');
  let mac = 0, anim = ESTILOS.smooth(), ultimo = -1e9, roda = new Fluido(10, 40);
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
    const pos = [mac, anim.quadro(t)];
    pos.forEach((p, k) => {
      listas[k].mostra(p);
      const H = hist[k], u = H[H.length - 1];
      if (u && p !== u[1] && k === 0) H.push([t - .1, u[1]]);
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
  let ligado = false;
  const pausa = on => { pausado = on; pausar.textContent = T(on ? 'Continuar' : 'Pausar'); agenda(); };
  aoTrocar.push(() => { pausar.textContent = T(pausado ? 'Continuar' : 'Pausar'); modo(ligado); });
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
  /* Roda de verdade: só depois do botão, para nunca prender a rolagem da página. */
  const testar = $('#testar');
  const modo = on => { palco.classList.toggle('ativo', on); testar.setAttribute('aria-pressed', on); testar.textContent = T(on ? 'Use o scroll sobre as janelas (Esc sai)' : 'Testar com o meu scroll'); };
  let entrou = false, sentido = 0, total = 0, dados = 0, ultEv = 0;
  testar.addEventListener('click', () => { ligado = !ligado; entrou = false; modo(ligado); });
  addEventListener('keydown', e => { if (e.key === 'Escape' && ligado) { ligado = false; modo(false); } });
  palco.addEventListener('pointerenter', () => { entrou = true; });
  palco.addEventListener('pointerleave', () => { if (ligado && entrou) { ligado = false; modo(false); } });
  palco.addEventListener('wheel', e => {
    if (!ligado || e.ctrlKey || Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
    e.preventDefault();
    const t = performance.now(), dir = Math.sign(e.deltaY); if (!dir) return;
    // Mouse comum: deltas em linhas ou quebrados (4,000244 por clique do scroll). Cada evento é um passo.
    if (e.deltaMode !== 0 || !Number.isInteger(e.deltaY)) { ultEv = 0; manual(dir); return; }
    // Scroll já suavizado (BetterMouse, trackpad): muitos eventos pequenos para um passo só.
    // O primeiro conta na hora; depois, só a distância que passar de cada 100 px conta outro.
    // A cauda chega com pausas de até 300 ms entre eventos: pausa curta não é passo novo.
    if (t - ultEv > 450 || dir !== sentido) { sentido = dir; total = 0; dados = 0; }
    ultEv = t; total += Math.abs(e.deltaY);
    while (dados < 1 || total > dados * 100 + 12) { dados++; manual(dir); }
  }, { passive: false });
})();

/* 2. Conversa: desliza, clica, e só uma das duas volta. */
(() => {
  const MSGS = [['Bom dia!'], ['Chegou a planta nova?', 1], ['Chegou hoje cedo.'], ['Manda a foto', 1], ['Está na sala.'], ['Ficou bonita perto da janela', 1], ['Pega sol de manhã.'], ['Precisa de água todo dia?', 1], ['Só duas vezes por semana.'], ['Combinado', 1], ['O endereço é o mesmo?'], ['É sim, pode vir', 1], ['Levo o bolo.'], ['Perfeito!', 1]];
  const ALVO = 8, DESLOC = 372, casos = $$('.conversa').map(el => {
    const m = $('.mensagens', el);
    MSGS.forEach(([t, eu]) => { const d = document.createElement('div'); d.className = 'msg' + (eu ? ' eu' : ''); d.textContent = T(t); aoTrocar.push(() => { d.textContent = T(t); }); m.append(d); });
    return { el, m, p: $('.ponteiro', el), v: $('.veredito', el), alvo: m.children[ALVO], volta: el.dataset.caso === 'volta' };
  });
  let rodada = 0;
  const etapas = $$('#etapas li'), etapa = n => etapas.forEach((e, i) => e.classList.toggle('agora', i === n));
  const espera = ms => new Promise(r => setTimeout(r, ms));
  function fim() { etapa(2); casos.forEach(c => { const d = c.volta ? 0 : DESLOC; c.m.style.transform = `translateY(${-d}px)`; c.alvo.classList.toggle('marcada', !c.volta); c.v.classList.add('mostra'); posiciona(c); }); }
  const posiciona = c => { c.p.style.transform = `translate(90px,${c.alvo.offsetTop - DESLOC + 26}px)`; };
  async function roda() {
    const eu = ++rodada, vivo = () => eu === rodada;
    if (reduzido.matches) { fim(); return; }
    casos.forEach(c => { c.m.getAnimations().forEach(a => a.cancel()); c.p.getAnimations().forEach(a => a.cancel()); c.m.style.transform = ''; c.alvo.classList.remove('marcada'); c.v.classList.remove('mostra'); c.p.style.transform = 'translate(150px,290px)'; });
    etapa(-1); await espera(500); if (!vivo()) return; etapa(0);
    await Promise.all(casos.map(c => c.m.animate([{ transform: 'none' }, { transform: `translateY(${-DESLOC}px)` }], { duration: 1500, easing: 'cubic-bezier(.23,1,.32,1)', fill: 'forwards' }).finished)).catch(() => {});
    if (!vivo()) return;
    await Promise.all(casos.map(c => c.p.animate([{ transform: 'translate(150px,290px)' }, { transform: `translate(90px,${c.alvo.offsetTop - DESLOC + 26}px)` }], { duration: 550, easing: 'cubic-bezier(.77,0,.175,1)', fill: 'forwards' }).finished)).catch(() => {});
    if (!vivo()) return;
    etapa(1);
    casos.forEach(c => {
      posiciona(c); c.p.getAnimations().forEach(a => a.cancel());
      const y = `translate(90px,${c.alvo.offsetTop - DESLOC + 26}px)`;
      c.p.animate([{ transform: y }, { transform: y + ' scale(.8)' }, { transform: y }], { duration: 200, easing: 'ease-out' });
      const o = document.createElement('div'); o.className = 'onda'; c.p.before(o);
      o.animate([{ transform: y + ' translate(-18px,-18px) scale(.3)', opacity: .9 }, { transform: y + ' translate(-18px,-18px) scale(1.7)', opacity: 0 }], { duration: 480, easing: 'cubic-bezier(.23,1,.32,1)' }).onfinish = () => o.remove();
      if (!c.volta) c.alvo.classList.add('marcada');
    });
    await espera(110); if (!vivo()) return;
    const v = casos.find(c => c.volta);
    v.m.animate([{ transform: `translateY(${-DESLOC}px)` }, { transform: 'none' }], { duration: 420, easing: 'cubic-bezier(.23,1,.32,1)', fill: 'forwards' });
    await espera(420); if (!vivo()) return;
    etapa(2); casos.forEach(c => c.v.classList.add('mostra'));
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
  $$('.app-tela').forEach(t => t.append(Object.assign(document.createElement('div'), { className: 'regua' })));
  let anim = new Fluido(30, 130), vivo = false, n = 0;
  const pinta = p => apps.forEach(a => a.lista.mostra(a.term ? Math.round(p / LH) * LH : p));
  function quadro() { const p = anim.quadro(performance.now()); pinta(p); if (anim.ativo) requestAnimationFrame(quadro); else vivo = false; }
  const girar = () => {
    if (!reduzido.matches) $$('.regua').forEach(r => r.animate([{ transform: 'scaleY(0)' }, { transform: 'none' }], { duration: 620, easing: 'cubic-bezier(.23,1,.32,1)' }));
    if (reduzido.matches) { pinta(++n * PASSO); return; }
    anim.passo(PASSO, performance.now()); if (!vivo) { vivo = true; requestAnimationFrame(quadro); }
  };
  $('#passo').addEventListener('click', girar);
  aoVer($('#apps'), () => { if (!reduzido.matches) setTimeout(girar, 900); }, .5);
})();

/* 4. Abas dos ajustes. */
(() => {
  const abas = $$('[role=tab]'), fotos = $$('.fotos img'), painel = $('#foto'), fundo = $('.aba-fundo');
  let atual = 0;
  const mede = () => { const a = abas[atual]; fundo.style.width = a.offsetWidth + 'px'; fundo.style.transform = `translateX(${a.offsetLeft}px)`; };
  const escolhe = (i, foco) => {
    const dir = i >= atual ? 1 : -1; atual = i;
    abas.forEach((b, k) => { b.setAttribute('aria-selected', k === i); b.tabIndex = k === i ? 0 : -1; });
    fotos.forEach((f, k) => { const on = k === i; f.style.setProperty('--dir', (on ? dir : -dir) * 36 + 'px'); if (on) { f.style.transition = 'none'; f.offsetWidth; f.style.transition = ''; } f.classList.toggle('ativa', on); });
    painel.setAttribute('aria-labelledby', abas[i].id); mede(); if (foco) abas[i].focus();
  };
  abas.forEach((a, i) => {
    a.addEventListener('click', () => escolhe(i));
    a.addEventListener('keydown', e => {
      const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
      if (d) { e.preventDefault(); escolhe((i + d + abas.length) % abas.length, true); }
    });
  });
  new ResizeObserver(mede).observe(abas[0]); aoTrocar.push(mede);
  document.fonts?.ready.then(mede); mede();
})();

/* 5. Corrida dos quatro estilos: cada bola anda os mesmos três passos. */
(() => {
  const pistas = $$('.pista');
  const corre = p => {
    const bola = $('i', p), a = ESTILOS[p.dataset.estilo](), larg = $('.trilha', p).offsetWidth - 30;
    p.rodada = (p.rodada || 0) + 1; const eu = p.rodada;
    if (reduzido.matches) { bola.style.transform = `translateX(${larg}px)`; return; }
    p.classList.add('correndo'); bola.style.transform = '';
    const t0 = performance.now() + 250; let dados = 0, fim = 0;
    const q = () => {
      if (p.rodada !== eu) return;
      const t = performance.now();
      while (dados < 3 && t >= t0 + dados * 520) { a.passo(100, t0 + dados * 520); dados++; }
      bola.style.transform = `translateX(${a.quadro(t) / 300 * larg}px)`;
      if (dados === 3 && !a.ativo) { if (!fim) fim = t; if (t - fim > 500) { p.classList.remove('correndo'); return; } }
      requestAnimationFrame(q);
    };
    requestAnimationFrame(q);
  };
  const todas = () => pistas.forEach(corre);
  pistas.forEach(p => p.addEventListener('click', () => corre(p)));
  $('#correr').addEventListener('click', todas);
  aoVer($('#pistas'), todas, .5);
})();

/* 6. Voltar e avançar: a página entra pelo lado de onde veio. */
(() => {
  const dados = [['Início', 'exemplo.com', [92, 80, 88, 60]], ['Receitas', 'exemplo.com/receitas', [70, 95, 84, 90]], ['Pão de casa', 'exemplo.com/receitas/pao', [88, 64, 92, 76]]];
  const cx = $('.paginas'), end = $('.endereco'), setas = $$('.nav-topo svg');
  const pags = dados.map(([n, , ls], i) => { const d = document.createElement('div'); d.className = 'pagina'; d.dataset.p = i; const b = document.createElement('b'); b.textContent = T(n); aoTrocar.push(() => { b.textContent = T(n); }); d.append(b); ls.forEach(w => { const u = document.createElement('u'); u.style.width = w + '%'; d.append(u); }); cx.append(d); return d; });
  let i = 1, dir = 1, tempo = 0;
  const pinta = () => {
    pags.forEach((p, k) => { p.style.transform = k === i ? 'none' : k < i ? 'translateX(-28%)' : 'translateX(101%)'; p.style.filter = k < i ? 'brightness(.9)' : 'none'; });
    end.textContent = dados[i][1]; setas[0].classList.toggle('fim', i === 0); setas[1].classList.toggle('fim', i === 2);
  };
  const ir = d => { const n = i + d; if (n < 0 || n > 2) return; i = n; const s = setas[d < 0 ? 0 : 1]; s.classList.add('aperta'); setTimeout(() => s.classList.remove('aperta'), 220); pinta(); };
  $$('[data-ir]').forEach(b => b.addEventListener('click', () => { clearInterval(tempo); tempo = -1; ir(+b.dataset.ir); }));
  pinta();
  new IntersectionObserver(([e]) => {
    if (tempo === -1) return; clearInterval(tempo); tempo = 0;
    if (e.isIntersecting && !reduzido.matches) { let n = 0; tempo = setInterval(() => { if (i === 2) dir = -1; else if (i === 0) dir = 1; ir(dir); if (++n >= 4) clearInterval(tempo); }, 1700); }
  }, { threshold: .5 }).observe($('#navegador'));
})();

/* 7. Cursor: o mesmo movimento da mão, devagar e rápido. */
(() => {
  const ch = $('#acelera'), cursos = $$('.curso'), setas = $$('.seta-c');
  const anda = () => {
    const on = ch.getAttribute('aria-checked') === 'true', w = cursos[0].offsetWidth;
    const dist = on ? [w * .3, w * .8] : [w * .56, w * .56];
    setas.forEach((s, k) => {
      s.getAnimations().forEach(a => a.cancel());
      s.style.transform = `translateX(${dist[k]}px)`;
      if (!reduzido.matches) s.animate([{ transform: 'none' }, { transform: `translateX(${dist[k]}px)` }], { duration: k ? 420 : 1500, delay: 250, fill: 'backwards', easing: 'cubic-bezier(.77,0,.175,1)' });
    });
  };
  ch.addEventListener('click', () => { ch.setAttribute('aria-checked', ch.getAttribute('aria-checked') !== 'true'); anda(); });
  aoVer($('#mesa'), anda, .5);
  new ResizeObserver(() => { if (setas[0].style.transform) anda(); }).observe(cursos[0]);
})();

/* 8. Página: títulos, barra, medidor, passos. */
(() => {
  const divide = h => {
    const ps = h.textContent.split(' '); h.setAttribute('aria-label', h.textContent); h.textContent = '';
    ps.forEach((t, i) => {
      const p = document.createElement('span'), s = document.createElement('span');
      p.className = 'p'; p.setAttribute('aria-hidden', 'true'); s.textContent = t; s.style.setProperty('--a', Math.round(70 * i ** .85) + 'ms');
      p.append(s); h.append(p, i < ps.length - 1 ? ' ' : '');
    });
  };
  const titulos = $$('[data-revela]'); titulos.forEach(divide);
  aoTrocar.push(() => titulos.forEach(divide));
  $$('[data-linhas] > div').forEach((d, i) => d.style.setProperty('--a', 120 + 110 * i + 'ms'));
  const io = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) { e.target.classList.add('visto'); io.unobserve(e.target); } }), { rootMargin: '0px 0px -22% 0px' });
  $$('.cena').forEach(c => io.observe(c));

  const barra = $('#barra'), med = $('.medidor .dentes'), grande = $('.corpo .dentes'), mouse = $('.mouse-grande'), final = $('.roda-final .dentes'), passos = $('#passos'), lis = $$('#passos li');
  const links = $$('nav a[href^="#"]:not(.nav-baixar)').map(a => [a, $(a.getAttribute('href'))]);
  let pede = false;
  const rola = () => {
    pede = false;
    const y = scrollY, vh = innerHeight;
    barra.classList.toggle('solta', y > vh * .55);
    if (!reduzido.matches) {
      med.style.transform = `translateY(${-(y * .08) % 9}px)`;
      final.style.transform = `translateY(${-(y * .25) % 22}px)`;
      if (y < vh * 1.2) { grande.style.transform = `translateY(${-(y * .35) % 22}px)`; mouse.style.transform = `translateY(${y * .22}px)`; }
    }
    const r = passos.getBoundingClientRect(), f = Math.min(1, Math.max(0, (vh * .62 - r.top) / r.height));
    passos.style.setProperty('--feito', reduzido.matches ? 1 : f.toFixed(3));
    lis.forEach(l => l.classList.toggle('feito', reduzido.matches || l.getBoundingClientRect().top < vh * .64));
    let dono = null; links.forEach(([a, s]) => { if (s.getBoundingClientRect().top < vh * .4) dono = a; });
    links.forEach(([a]) => a === dono ? a.setAttribute('aria-current', 'true') : a.removeAttribute('aria-current'));
  };
  addEventListener('scroll', () => { if (!pede) { pede = true; requestAnimationFrame(rola); } }, { passive: true });
  addEventListener('resize', rola); rola();
})();
