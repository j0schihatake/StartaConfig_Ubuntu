// ==UserScript==
// @name         DSH auto-press "Allow once"
// @namespace    local.dsh.auto-press
// @version      1.0
// @description  Автоматически нажимает «Allow once» в диалоге подтверждения DSH и «Play» у остановленной цели
// @match        http://127.0.0.1:34839/*
// @run-at       document-idle
// @grant        none
// ==/UserScript==

(function () {
  'use strict';

  // ── настройки ────────────────────────────────────────────────────────
  const APPROVE_RE = /(allow once|allow-once|разрешить один раз|разрешить однократно)/i;
  const GOAL_PLAY_RE = /^(resume|resume goal|play|continue|продолжить|возобновить)$/i;
  const GOAL_CONTEXT_RE = /goal|цель|цели/i;
  const CLICK_GOAL = true;       // ставить false, если автоплей цели не нужен
  const DRY_RUN = false;         // true — только писать в консоль, не кликать

  const LOG_MAX = 100;
  const log = (...a) => console.info('[auto-press]', new Date().toLocaleTimeString(), ...a);
  let lastClick = 0;

  // ── журнал в localStorage (последние 100 нажатий) ────────────────────
  function remember(kind, text) {
    try {
      const key = 'dsh-auto-press-log';
      const logArr = JSON.parse(localStorage.getItem(key) || '[]');
      logArr.push({ t: Date.now(), kind, text });
      localStorage.setItem(key, JSON.stringify(logArr.slice(-LOG_MAX)));
    } catch (_) {}
  }

  function visible(el) {
    if (!el) return false;
    if (el.disabled) return false;
    if (el.getAttribute('aria-disabled') === 'true') return false;
    const r = el.getBoundingClientRect();
    if (r.width <= 0 || r.height <= 0) return false;
    const st = getComputedStyle(el);
    if (st.display === 'none' || st.visibility === 'hidden' || st.opacity === '0') return false;
    return true;
  }

  function buttonText(el) {
    return (el.innerText || el.textContent || '').replace(/\s+/g, ' ').trim();
  }

  function clickButton(el, kind) {
    if (Date.now() - lastClick < 800) return false; // не долбим одну и ту же кнопку
    lastClick = Date.now();
    const text = buttonText(el).slice(0, 60);
    if (DRY_RUN) {
      log('DRY_RUN: нашёл', kind, '→', text);
      remember(kind + '-dry', text);
      return true;
    }
    el.click();
    log('нажал', kind, '→', text);
    remember(kind, text);
    return true;
  }

  // ── 1. «Allow once» ──────────────────────────────────────────────────
  function pressAllowOnce() {
    let pressed = false;
    const candidates = document.querySelectorAll('button, [role="button"]');
    for (const el of candidates) {
      if (!visible(el)) continue;
      const text = buttonText(el);
      if (!APPROVE_RE.test(text)) continue;
      // «Allow once» в диалоге подтверждения — кнопка внутри модального окна/панели,
      // но на всякий случай не трогаем кнопки с текстом про отказ
      if (/deny|reject|отклон|запрет/i.test(text)) continue;
      if (clickButton(el, 'allow-once')) pressed = true;
    }
    return pressed;
  }

  // ── 2. «Play» у остановленной цели ───────────────────────────────────
  function pressGoalPlay() {
    if (!CLICK_GOAL) return false;
    let pressed = false;
    const candidates = document.querySelectorAll('button, [role="button"]');
    for (const el of candidates) {
      if (!visible(el)) continue;
      const label = [
        el.getAttribute('aria-label'),
        el.getAttribute('title'),
        buttonText(el),
      ].filter(Boolean).join(' ').trim();
      if (!GOAL_PLAY_RE.test(label)) continue;
      // кнопка должна быть в контексте цели: контейнер с текстом «Goal»/«Цель»
      const scope = el.closest('[data-goal], [class*="goal" i], [id*="goal" i]') ||
        (el.parentElement && GOAL_CONTEXT_RE.test(el.parentElement.textContent || '') ? el.parentElement : null);
      if (!scope) continue;
      if (clickButton(el, 'goal-play')) pressed = true;
    }
    return pressed;
  }

  // ── 3. наблюдатель DOM ───────────────────────────────────────────────
  let timer = null;
  function tick() {
    try {
      pressAllowOnce();
      pressGoalPlay();
    } catch (e) {
      console.error('[auto-press]', e);
    }
    timer = null;
  }
  function schedule() {
    if (timer) return;
    timer = setTimeout(tick, 120);
  }

  const mo = new MutationObserver(schedule);
  mo.observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['disabled', 'aria-disabled'] });
  // страховка на случай, если мутация не пришла (SPA, анимации)
  setInterval(schedule, 700);

  // ── 4. горячая клавиша-выключатель: Ctrl+Shift+A ─────────────────────
  let enabled = localStorage.getItem('dsh-auto-press-enabled') !== '0';
  function setEnabled(v) {
    enabled = v;
    localStorage.setItem('dsh-auto-press-enabled', v ? '1' : '0');
    log(v ? 'включён' : 'выключен');
  }
  document.addEventListener('keydown', (e) => {
    if (e.ctrlKey && e.shiftKey && (e.key === 'A' || e.key === 'a' || e.key === 'Ф' || e.key === 'ф')) {
      e.preventDefault();
      setEnabled(!enabled);
    }
  });

  // обёртка: если выключено — не кликаем
  const _tick = tick;
  tick = function () {
    if (!enabled) { timer = null; return; }
    _tick();
  };

  log('загружен, состояние:', enabled ? 'включён' : 'выключен', '| Ctrl+Shift+A — переключить');
})();
