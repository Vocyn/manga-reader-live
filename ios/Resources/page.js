// Runs beside the page's own scripts, in its own world: finds the manga pictures, scrolls to them, says where they are and draws the highlight.
// It reads no picture data and sends nothing anywhere; the app only gets positions.
window.mr = (() => {
  const wait = ms => new Promise(r => setTimeout(r, ms));
  let cur = null, curSrc = '', layer = null, frame = null, word = null, dots = [], loop = 0, paint = {}, show = null, hidden = [];
  const rect = e => e.getBoundingClientRect();
  // Until it is loaded a picture often has a tiny stand-in, with the real address beside it
  const later = e => { const u = (e.dataset.src || e.dataset.lazySrc || e.dataset.original || '').trim(); if (!u) return ''; try { return new URL(u, location.href).href } catch { return '' } };
  const address = e => { if (e.tagName === 'CANVAS') return 'canvas'; const u = e.currentSrc || e.src || ''; return (!u || u.startsWith('data:') && !loaded(e)) && later(e) || u };
  const family = e => { const u = address(e); if (u === 'canvas' || !u) return u || '-'; if (/^(blob|data):/.test(u)) return u.slice(0, 4); try { return new URL(u, location.href).host } catch { return '-' } };
  const loaded = e => e.tagName === 'CANVAS' ? e.width > 100 : e.complete && e.naturalWidth > 100;
  // The manga pictures are the biggest family of wide pictures that come from one address. Ads are few.
  function pages() {
    const by = {};
    for (const e of document.querySelectorAll('img,canvas')) {
      const r = rect(e); if (r.width <= innerWidth * .45 || r.height < 40 || layer && layer.contains(e)) continue;
      if (loaded(e) && r.height < r.width * .3) continue;                              // banners
      const k = family(e); (by[k] = by[k] || []).push(e);
    }
    const tall = l => l.reduce((a, e) => a + rect(e).height, 0);
    return (Object.values(by).sort((a, b) => b.length - a.length || tall(b) - tall(a))[0] || []).sort((a, b) => a.compareDocumentPosition(b) & 4 ? -1 : 1);
  }
  // A picture between these two (or, without the first, on the screen before the second) that is still loading
  const waiting = e => !loaded(e) && e.getClientRects().length > 0 && (!e.complete || /^(data:|$)/.test(e.currentSrc || e.src || ''));
  const after = (a, b) => !!(a.compareDocumentPosition(b) & 4);
  const gap = (a, b) => [...document.images].some(e => e !== a && e !== b && after(e, b) && (a ? after(a, e) : rect(e).bottom > -5 && rect(e).top < innerHeight) && waiting(e) && family(e) === family(b));
  const seen = e => { const r = rect(e); return Math.max(0, Math.min(innerHeight, r.bottom) - Math.max(0, r.top)) * Math.max(0, Math.min(innerWidth, r.right) - Math.max(0, r.left)) };
  function scroller(e) {                                                              // the box this picture scrolls in, or the page itself
    for (let p = e.parentElement; p && p !== document.body && p !== document.documentElement; p = p.parentElement)
      if (p.scrollHeight > p.clientHeight + 4 && p.clientHeight > innerHeight * .4 && /auto|scroll|overlay/.test(getComputedStyle(p).overflowY)) return p;
    return document.scrollingElement || document.documentElement;
  }
  function where() {
    if (!cur || !cur.isConnected) return null;
    const r = rect(cur), v = window.visualViewport, l = pages(), n = l.indexOf(cur);
    return { x: r.x, y: r.y, w: r.width, h: r.height, vx: v ? v.offsetLeft : 0, vy: v ? v.offsetTop : 0, vw: v ? v.width : innerWidth, vh: v ? v.height : innerHeight, n, of: l.length, kind: address(cur).match(/^(canvas|blob|data)/)?.[0] || 'img' };
  }
  // Wait until the picture is there and nothing moves any more (pages above it may still be loading and pushing it down)
  async function settle(put, most) {
    let was = null, still = 0; const end = Date.now() + (most || 9000);
    while (Date.now() < end) {
      await wait(50); if (!cur || !cur.isConnected) return null;
      const r = rect(cur), now = [r.top, r.height, r.width].map(Math.round).join();
      still = now === was ? still + 1 : 0; was = now;
      if (still >= 2 && loaded(cur)) { if (put && !await put()) { still = 0; continue } return where() }
    }
    return loaded(cur) ? where() : null;
  }
  // Own little scroll movement: the browser's smooth scrolling reports places that are not on the screen yet
  async function slide(s, by, ms) {
    const a = s.scrollTop, t = performance.now();
    for (let k = 0; k < 1;) {
      k = ms ? Math.min(1, (performance.now() - t) / ms) : 1; s.scrollTo({ top: a + by * (1 - (1 - k) ** 3), behavior: 'instant' });
      if (k < 1) await new Promise(r => { const id = setTimeout(r, 40); requestAnimationFrame(() => { clearTimeout(id); r() }) });
    }
    return Math.abs(s.scrollTop - a) >= 2;
  }
  // from: 0 = top of the picture at the top of the screen. null = in the middle if it fits, else its top
  async function place(from, smooth) {
    const r = rect(cur), H = innerHeight, s = scroller(cur);
    const want = from != null ? Math.max(8 - from * r.height, Math.min(8, H - 8 - r.height)) : r.height <= H ? (H - r.height) / 2 : 8, by = r.top - want;
    if (Math.abs(by) < 3) return true;
    return !await slide(s, by, smooth ? 280 : 0);                                     // did not move: the end of the page
  }
  async function go(step, from) {                                                     // step 0: the picture on the screen, 1: the next, -1: the one before, null: stay
    let l = pages();
    for (let k = 0; k < 12 && step === 0 && !l.some(loaded); k++) { await wait(250); l = pages() }     // the page is still loading
    if (step !== null) {
      if (step === 0) {
        // Scrolled far ahead, to a picture the site hasn't loaded yet: wait for it, don't go back to the first page. Else the nearest one.
        for (let k = 0; k < 10 && l.length && !l.some(e => seen(e) > 0) && scroller(l[0]).scrollTop > innerHeight * .5; k++) { await wait(250); l = pages() }
        const off = e => { const r = rect(e); return Math.max(r.top - innerHeight, -r.bottom, 0) };
        // The first one that is mostly there, else the one with most on the screen. A small one still loading counts: it is the page before the big one below.
        const most = e => { const r = rect(e); return seen(e) >= .6 * Math.min(r.width * r.height, innerWidth * innerHeight) }, pick = l => l.find(most) || l.slice().sort((a, b) => seen(b) - seen(a) || off(a) - off(b))[0] || null;
        cur = pick(l); for (let k = 0; k < 24 && cur && gap(null, cur); k++) { await wait(250); cur = pick(pages()) }
      }
      else {
        let i = l.indexOf(cur);
        if (i < 0 || address(cur) !== curSrc) i = l.findIndex(e => address(e) === curSrc);
        if (i < 0) i = l.findIndex(e => rect(e).top > innerHeight * .4) - 1;
        for (let k = 0; k < 12 && !l[i + step] && step > 0; k++) {                    // more pages may come when the end gets near
          const s = scroller(l[l.length - 1] || document.body), b = s.scrollTop; s.scrollBy({ top: innerHeight * .5, behavior: 'instant' }); await wait(250); l = pages();
          i = l.findIndex(e => address(e) === curSrc); if (i < 0) i = l.findIndex(e => rect(e).top > innerHeight * .4) - 1; if (s.scrollTop === b && k > 2) break;
        }
        const was = l[i]; cur = l[i + step] || null;
        for (let k = 0; k < 24 && step === 1 && was && cur && gap(was, cur); k++) { await wait(250); l = pages(); i = l.indexOf(was); if (i < 0) break; cur = l[i + 1] || cur }      // the next page is still loading, the one after it is there
      }
    }
    if (!cur) return null;
    curSrc = address(cur); const r = rect(cur);
    if (step === 0 && from == null && r.height > innerHeight && r.top < 8) from = Math.min((8 - r.top) / r.height, 1 - (innerHeight - 16) / r.height);     // in the middle of a tall picture: start there
    await place(from, true); let tries = 0;
    const p = await settle(async () => ++tries > 6 || await place(from, false)); if (cur) curSrc = address(cur); return p;
  }
  // Floating ads, menus and cookie boxes would be in the picture: out of sight while the app reads, back afterwards
  function hide() {
    const keep = new Set(); for (const p of pages()) for (let e = p; e; e = e.parentElement) keep.add(e);
    let n = 0;
    for (const e of document.querySelectorAll('body *')) {
      if (keep.has(e) || e === layer || layer && layer.contains(e)) continue;
      const s = getComputedStyle(e); if (s.position !== 'fixed' && s.position !== 'sticky' || s.visibility === 'hidden') continue;
      for (const c of [e, ...e.querySelectorAll('*')]) { hidden.push([c, c.style.getPropertyValue('visibility'), c.style.getPropertyPriority('visibility')]); c.style.setProperty('visibility', 'hidden', 'important') }
      n++;
    }
    return n;
  }
  function unhide() { for (const [e, v, p] of hidden.splice(0).reverse()) v ? e.style.setProperty('visibility', v, p) : e.style.removeProperty('visibility') }

  // The highlight: a layer over everything that follows the picture. Boxes are parts of the picture, 0...1
  const css = (e, o) => { for (const k in o) e.style.setProperty(k, o[k], 'important'); return e };
  function box(style) { const e = css(document.createElement('div'), { position: 'absolute', 'box-sizing': 'border-box', 'pointer-events': 'none', display: 'none', margin: '0', ...style }); layer.appendChild(e); return e }
  function gone() { if (layer) { layer.remove(); word.remove(); layer = null } }
  function ready() {
    if (layer && layer.isConnected && word.isConnected) return; gone();
    layer = css(document.createElement('div'), { position: 'fixed', left: '0', top: '0', width: '0', height: '0', 'z-index': '2147483647', 'pointer-events': 'none', visibility: 'visible' });
    document.documentElement.appendChild(layer); dots = [];
    frame = box({ border: '3px solid ' + (paint.frame || '#d8932a'), 'border-radius': '14px', background: paint.fill || 'rgba(238,195,132,.16)', 'box-shadow': '0 0 0 1.5px rgba(255,255,255,.85)' });     // the light line around it: for black pages
    // The spoken word: like a marker pen, black letters stay black. Not in the layer: it could then only mix with the layer, not with the page below.
    word = css(document.createElement('div'), { position: 'fixed', 'z-index': '2147483646', 'box-sizing': 'border-box', 'pointer-events': 'none', display: 'none', margin: '0', visibility: 'visible', 'border-radius': '4px', background: paint.word || 'rgba(245,178,60,.8)', 'mix-blend-mode': 'multiply' });
    document.documentElement.appendChild(word);
  }
  function put(e, b, grow) {
    if (!b || !cur) { css(e, { display: 'none' }); return }
    const r = rect(cur); css(e, { display: 'block', left: r.x + b[0] * r.width - grow + 'px', top: r.y + b[1] * r.height - grow + 'px', width: (b[2] - b[0]) * r.width + 2 * grow + 'px', height: (b[3] - b[1]) * r.height + 2 * grow + 'px' });
  }
  function draw() {
    loop = 0; if (!show) return;
    put(frame, show.box, 5); put(word, show.words && show.words[show.at], 2); dots.forEach((d, i) => put(d, show.all && show.all[i], 1)); loop = requestAnimationFrame(draw);
  }
  function mark(box_, words, all, look) {                                             // look: the colours of the app's look
    if (look && look.frame !== paint.frame) { paint = look; gone() }
    ready(); show = { box: box_, words, at: -1, all };
    const want = all ? all.length : 0;
    while (dots.length < want) { const d = box({ border: '2px dashed #0a84ff', 'border-radius': '8px' }), t = css(document.createElement('b'), { position: 'absolute', left: '-2px', top: '-2px', background: '#0a84ff', color: '#fff', font: 'bold 12px -apple-system', padding: '1px 5px', 'border-radius': '6px' }); t.textContent = dots.length + 1; d.appendChild(t); dots.push(d) }
    while (dots.length > want) dots.pop().remove();
    if (!loop) loop = requestAnimationFrame(draw);
  }
  function at(n) { if (show) show.at = n }
  function clear() { show = null; if (loop) cancelAnimationFrame(loop); loop = 0; gone() }
  function hit(x, y) {                                                                // a tap: which part of which picture
    const e = pages().find(e => { const r = rect(e); return x >= r.left && x <= r.right && y >= r.top && y <= r.bottom }); if (!e) return null;
    const same = e === cur, r = rect(e); return { same, x: (x - r.x) / r.width, y: (y - r.y) / r.height };
  }
  // Is the picture (and this bubble of it) still on the screen, or did the user scroll away?
  const near = b => !!cur && cur.isConnected && address(cur) === curSrc && seen(cur) > .3 * Math.min(rect(cur).width * rect(cur).height, innerWidth * innerHeight) && (!b || rect(cur).top + b[3] * rect(cur).height > 10 && rect(cur).top + b[1] * rect(cur).height < innerHeight - 10);
  return { go, where, hide, unhide, mark, at, clear, hit, near, count: () => pages().length };
})(); 0
