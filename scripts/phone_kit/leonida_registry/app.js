// Leonida Registry phone-kit page driver. Shared by Wing It and Berth Control.
// The Luau mod builds the exact rows (the same screen list the old overlay drew) and answers
// registry.* calls on the game tick. This page renders the rows and uses phone-kit's normal
// phone navigation: d-pad / arrows move the highlight, A / Enter selects, left/right changes
// a chooser, B / Backspace goes back (and closes the app from the main screen).
(() => {
  const APP = document.body.dataset.app || 'wing-it';
  const THEME = document.body.dataset.theme || 'wing';
  const ART = {
    'wing-it': {
      icon: '/leonida_registry/icons/wingit.png',
      title: 'Wing It', tagline: 'Just file it and fly.', badge: 'PILOT',
      header: '/leonida_registry/art/wingit-header.png',
    },
    'berth-control': {
      icon: '/leonida_registry/icons/berthcontrol.png',
      title: 'Berth Control', tagline: 'No slip-ups.', badge: 'CAPTAIN',
      header: '/leonida_registry/art/berthcontrol-header.png',
    },
    'yachts-baby': {
      icon: '/leonida_registry/icons/yachtsbaby.png',
      title: 'Yachts Baby!', tagline: "Because you're worth it.", badge: 'TYCOON',
      header: '/leonida_registry/art/yachtsbaby-header.png',
      splash: 'Chilling the champagne...',
    },
  }[APP] || {};

  const PREVIEW = window.__LR_PREVIEW__ || null;
  const $ = (id) => document.getElementById(id);
  const state = { view: null, json: '', selectedRow: null, busy: false, started: false, carouselPage: 0 };

  function call(fn, ...args) {
    if (PREVIEW && typeof PREVIEW.call === 'function') return PREVIEW.call(fn, args);
    return phone.call(fn, ...args);
  }

  function el(tag, cls, text) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text !== undefined && text !== null) n.textContent = String(text);
    return n;
  }

  function buildHeader() {
    const header = $('header');
    header.className = 'appheader ' + THEME;
    header.style.backgroundImage = `url("${ART.header}")`;
    $('appicon').src = ART.icon;
    $('wordmark').textContent = ART.title;
    $('tagline').textContent = ART.tagline;
    $('rolebadge').textContent = ART.badge;
    document.title = ART.title;
  }

  function showSplash() {
    const body = $('body');
    if (!body) return;
    const wrap = el('div', 'splash');
    const mark = el('div', 'splash-mark');
    const icon = el('img', 'splash-icon');
    icon.src = ART.icon || '';
    icon.alt = '';
    icon.draggable = false;
    mark.appendChild(icon);
    wrap.appendChild(mark);
    wrap.appendChild(el('div', 'splash-title', ART.title || ''));
    wrap.appendChild(el('div', 'splash-sub', ART.tagline || ''));
    const bar = el('div', 'splash-bar');
    bar.appendChild(el('i'));
    wrap.appendChild(bar);
    wrap.appendChild(el('div', 'splash-note', ART.splash || 'Opening your registry...'));
    body.replaceChildren(wrap);
  }

  function rowButton(row, index, targetRow) {
    const isChoice = row.kind === 'choice';
    const hasThumb = !isChoice && typeof row.image === 'string' && row.image !== '';
    const b = el('button', 'row action');
    b.type = 'button';
    b.dataset.row = String(index);
    if (row.kind === 'action' && row.style === 'price') b.classList.add('price');
    if (isChoice) {
      b.classList.add('choice');
      b.dataset.choice = '1';
    }
    if (hasThumb) {
      b.classList.add('has-thumb');
      const img = el('img', 'thumb');
      img.src = row.image;
      img.alt = '';
      img.draggable = false;
      b.appendChild(img);
    }
    b.appendChild(el('span', 'label', row.label));
    if (isChoice) {
      const choices = row.choices || [];
      const idx = Math.max(1, Math.min(choices.length, Number(row.value) || 1));
      b.appendChild(el('span', 'detail accent', `< ${choices[idx - 1] ?? ''} >`));
    } else if (row.detail !== undefined && row.detail !== '') {
      const cls = row.style === 'price' ? 'detail money' : row.style === 'accent' ? 'detail accent' : 'detail';
      b.appendChild(el('span', cls, row.detail));
    } else {
      b.appendChild(el('span', 'chev', '>'));
    }
    if (index === targetRow) b.setAttribute('autofocus', '');
    return b;
  }

  function buildRow(row, index, targetRow) {
    switch (row.kind) {
      case 'header':
        return el('div', 'row header', row.label);
      case 'info':
        return el('div', 'row info', row.label);
      case 'note':
        return el('div', 'row note', row.label);
      case 'balance': {
        const n = el('div', 'row balance');
        if (row.has_balance) {
          const bank = el('div', 'bal-cell bank');
          bank.appendChild(el('span', 'cap', 'BANK'));
          bank.appendChild(el('span', 'amt', row.bank_text || '$0'));
          const cash = el('div', 'bal-cell cash');
          cash.appendChild(el('span', 'cap', 'CASH'));
          cash.appendChild(el('span', 'amt small', row.wallet_text || '$0'));
          n.appendChild(bank);
          n.appendChild(cash);
        } else {
          n.appendChild(el('span', 'amt small', 'Cash unavailable'));
        }
        return n;
      }
      case 'photo': {
        const specs = Array.isArray(row.specs) ? row.specs.filter((x) => typeof x === 'string' && x !== '') : [];
        const pages = specs.length > 0 ? 2 : 1;
        const page = Math.min(state.carouselPage, pages - 1);
        const n = el('div', 'row photo' + (pages > 1 ? ' has-pages' : ''));
        if (page === 0) {
          const img = el('img');
          img.src = row.image || '';
          img.alt = '';
          img.draggable = false;
          n.appendChild(img);
        } else {
          const card = el('div', 'spec-panel');
          const title = row.spec_title ? String(row.spec_title) : '';
          if (title) card.appendChild(el('div', 'spec-title', title));
          const lines = specs.filter((line, i) => !(i === 0 && title && line.toLowerCase() === title.toLowerCase()));
          const list = el('div', 'spec-list');
          for (let i = 0; i < lines.length; i++) {
            list.appendChild(el('div', 'spec-line', lines[i]));
          }
          card.appendChild(list);
          n.appendChild(card);
        }
        if (row.tag) n.appendChild(el('span', 'tag', String(row.tag).toUpperCase()));
        const dots = el('div', 'dots');
        for (let i = 0; i < pages; i++) {
          const dot = el('i');
          if (i === page) dot.classList.add('active');
          dots.appendChild(dot);
        }
        n.appendChild(dots);
        return n;
      }
      case 'action':
      case 'choice':
        return rowButton(row, index, targetRow);
      default:
        return el('div', 'row info', row.label || '');
    }
  }

  const selectable = (row) => row && (row.kind === 'action' || row.kind === 'choice');

  function pickTarget(rows) {
    if (state.selectedRow !== null && selectable(rows[state.selectedRow])) return state.selectedRow;
    for (let i = 0; i < rows.length; i++) if (selectable(rows[i])) return i;
    return -1;
  }

  function render(view, force) {
    if (!view || view.app !== APP) return;
    // Normalise so repeated polls of the same screen do not rebuild the DOM (keeps focus).
    const nextJson = JSON.stringify({ screen: view.screen, rows: view.rows, select_key: view.select_key, back_key: view.back_key });
    if (!force && nextJson === state.json) {
      state.view = view;
      return;
    }
    if (state.view && view.screen !== state.view.screen) {
      state.selectedRow = null;
      state.carouselPage = 0;
    }
    state.view = view;
    state.json = nextJson;

    const rows = view.rows || [];
    const target = pickTarget(rows);
    if (target >= 0) state.selectedRow = target;

    const body = $('body');
    body.replaceChildren();
    for (let i = 0; i < rows.length; i++) body.appendChild(buildRow(rows[i], i, target));
    if (target >= 0) {
      const targetNode = body.querySelector(`[data-row="${target}"]`);
      if (targetNode) targetNode.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    } else {
      body.scrollTop = 0;
    }

    $('select-key').textContent = view.select_key || 'A';
    $('back-key').textContent = view.back_key || 'B';
  }

  async function refresh(force) {
    if (state.busy) return;
    try {
      const res = await call('registry.state');
      render(res && res.view ? res.view : res, force);
    } catch (e) {
      if (!state.view) showLoadError(e);
    }
  }

  function showLoadError(e) {
    const body = $('body');
    if (!body) return;
    body.replaceChildren(el('div', 'row note', 'Leonida Registry is not responding.'));
    body.appendChild(el('div', 'row info', String(e && e.message ? e.message : e)));
  }

  async function act(fn, ...args) {
    if (state.busy) return;
    state.busy = true;
    try {
      const res = await call(fn, ...args);
      if (res && res.close) {
        if (res.view) render(res.view);
        phone.close();
        return;
      }
      if (res && res.view) render(res.view);
    } catch (e) {
      phone.log('leonida_registry ' + fn + ' failed: ' + (e && e.message ? e.message : e));
      await refresh(true);
    } finally {
      state.busy = false;
    }
  }

  function focusedRow() {
    const elNow = document.querySelector('.pk-focus');
    if (!elNow || !elNow.dataset || elNow.dataset.row === undefined) return null;
    return elNow;
  }

  // SDK focus navigation handles up/down, A (click) and B (phone-back). Left/right on a
  // chooser changes its value, matching the stock phone's option rows.
  phone.on('focus', (elNow) => {
    if (elNow && elNow.dataset && elNow.dataset.row !== undefined) state.selectedRow = Number(elNow.dataset.row);
  });

  function toggleCarousel() {
    if (!state.view) return false;
    const rows = state.view.rows || [];
    const hasSpecs = rows.some((r) => r && r.kind === 'photo' && Array.isArray(r.specs) && r.specs.length > 0);
    if (!hasSpecs) return false;
    state.carouselPage = state.carouselPage === 0 ? 1 : 0;
    render(state.view, true);
    return true;
  }

  phone.on('pad', (button, repeat) => {
    if (button !== 'left' && button !== 'right') return;
    const elNow = focusedRow();
    if (elNow && elNow.dataset && elNow.dataset.choice !== undefined) {
      // Luau row arrays are 1-based; data-row is the 0-based DOM index.
      act('registry.change', Number(elNow.dataset.row) + 1, button === 'left' ? -1 : 1);
      return;
    }
    toggleCarousel();
  });

  document.addEventListener('click', (e) => {
    const photo = e.target.closest ? e.target.closest('.row.photo.has-pages') : null;
    if (photo) {
      toggleCarousel();
      return;
    }
    const b = e.target.closest ? e.target.closest('button.row.action') : null;
    if (!b || !b.dataset || b.dataset.row === undefined) return;
    const idx = Number(b.dataset.row) + 1; // Luau rows are 1-based
    if (b.dataset.choice !== undefined) act('registry.change', idx, 1);
    else act('registry.activate', idx);
  });

  // B / Backspace: on inner screens go back one screen; on the main screen close the app.
  addEventListener('phone-back', (e) => {
    e.preventDefault();
    if (state.busy) return;
    act('registry.back');
  });

  phone.on('view', (view) => {
    if (view && view.app === APP) render(view);
  });

  async function tickClock() {
    let c = { hour: 14, minute: 32 };
    try {
      if (PREVIEW && typeof PREVIEW.clock === 'function') c = await PREVIEW.clock();
      else c = await phone.call('clock');
    } catch (e) {
      return;
    }
    if (!c || typeof c.hour !== 'number' || typeof c.minute !== 'number') return;
    let h = ((Math.floor(c.hour) % 24) + 24) % 24;
    const mm = String(Math.floor(c.minute) % 60).padStart(2, '0');
    const suffix = h >= 12 ? 'pm' : 'am';
    h = h % 12;
    if (h === 0) h = 12;
    $('clock').textContent = `${h}:${mm} ${suffix}`;
  }

  async function start() {
    if (state.started) return;
    state.started = true;
    buildHeader();
    showSplash();
    tickClock();
    setInterval(tickClock, 5000);
    try {
      const res = await call('registry.open');
      render(res && res.view ? res.view : res, true);
    } catch (e) {
      showLoadError(e);
    }
    setInterval(() => refresh(false), 1500);
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
})();
