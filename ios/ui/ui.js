"use strict";
/* The app's own screens: the user's sites, what was read last, search, settings and the bars around the page being read. The website itself is another web view behind this one and
   shows through #hole; it can never reach this page. The app is told what to do with tell(), and says how things stand with app.start(), app.state() and app.more().
   Everything the user saved is one text, D, that the app keeps on the phone. */
const $ = s => document.querySelector(s), NS = "http://www.w3.org/2000/svg";
const el = (t, a = {}, ...k) => { const e = document.createElement(t); for (const [n, v] of Object.entries(a)) n in e && n !== "autocorrect" ? e[n] = v : e.setAttribute(n, v); e.append(...k.filter(x => x != null && x !== false)); return e };
const draw = (t, a = {}, ...k) => { const e = document.createElementNS(NS, t); for (const n in a) e.setAttribute(n, a[n]); e.append(...k); return e };
const icon = n => draw("svg", { "aria-hidden": "true" }, draw("use", { href: "#" + n }));
const tell = q => window.webkit?.messageHandlers?.app?.postMessage(q);
let D = { sites: [], recent: [], look: "dark", list: false, words: true }, S = { state: "idle", status: "", address: "", title: "", line: "", word: -1, right: true, speed: .5 }, more = {}, tab = "sites", at = 0, from = null;
const save = () => tell({ do: "save", text: JSON.stringify(D) });
const note = t => { const n = $("#note"); n.textContent = t || ""; n.hidden = !t; clearTimeout(note.t); if (t) note.t = setTimeout(() => n.hidden = true, 4500) };

/* ---------- looks ---------- */
/* frame, fill, word: how the bubble and the spoken word are marked on the manga page */
const LOOKS = {
  dark: { name: "Dark", say: "Black, paper and gold", room: "#000000", frame: "#d8932a", fill: "rgba(238,195,132,.16)", word: "rgba(245,178,60,.8)" },
  ink: { name: "Ink", say: "White paper, black ink", room: "#fbfaf7", bright: true, frame: "#17171a", fill: "rgba(23,23,26,.05)", word: "rgba(23,23,26,.27)" },
  lume: { name: "Lume", say: "The glowing paint of a watch", room: "#060706", frame: "#55b52c", fill: "rgba(170,240,130,.16)", word: "rgba(140,232,88,.8)" },
  day: { name: "Daylight", say: "Soft white, and a patch of sun", room: "#f4f3f0", bright: true, frame: "#8a8272", fill: "rgba(255,226,150,.16)", word: "rgba(255,206,92,.8)" }
};
function look(n) { if (!Object.hasOwn(LOOKS, n)) n = "dark"; D.look = n; document.documentElement.dataset.look = n; const { room, bright, frame, fill, word } = LOOKS[n]; tell({ do: "look", room, bright: !!bright, paint: { frame, fill, word } }) }

/* ---------- names and links ---------- */
/* news.example.com -> example.com, reader.example.co.jp -> example.co.jp; the same as in Browser.swift */
const root = h => { const p = h.split("."); if (/^[\d.]+$/.test(h)) return h; return p.slice(p.length > 2 && p.at(-1).length === 2 && ["co", "com", "ne", "or", "org", "net", "ac", "go"].includes(p.at(-2)) ? -3 : -2).join(".") };
const web = u => { try { const x = new URL(u); return /^https?:$/.test(x.protocol) ? x : null } catch { return null } }, host = u => web(u)?.host.replace(/^www\./, "") ?? "", home = u => { const x = web(u); return x ? root(x.hostname) + (x.port && ":" + x.port) : "" };
/* what somebody typed or pasted -> a proper address, or null */
function link(t) { t = t.trim(); if (!t || /\s/.test(t)) return null; const x = web(/^[a-z][a-z\d+.-]*:\/\//i.test(t) ? t : "https://" + t); return x && !x.username && (/[^.]\.[^.]/.test(x.hostname) || x.hostname === "localhost") ? x.href : null }
/* page titles often end in the site's name: "Some Manga, Chapter 12 - Read online at Example" */
function tidy(t, u) { const p = (t || "").replace(/\s+/g, " ").trim().split(/\s+[|–—·-]\s+/); while (p.length > 1 && !/\d/.test(p.at(-1)) && p.slice(0, -1).some(x => /\d/.test(x))) p.pop(); return p.join(" - ") || host(u) }
const when = t => { const d = new Date(t), n = new Date, days = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 864e5); return days < 1 ? "today" : days === 1 ? "yesterday" : days < 7 ? days + " days ago" : d.toLocaleDateString("en", { day: "numeric", month: "long", ...(d.getFullYear() === n.getFullYear() ? {} : { year: "numeric" }) }) };
/* the saved site a page belongs to: the one it was opened from, else the one whose link is most alike (somebody may save two manga of one site) */
const alike = (a, b) => { let i = 0; while (i < a.length && a[i] === b[i]) i++; return i }, siteOf = (u, id = from) => { const h = home(u), L = h ? D.sites.filter(s => home(s.url) === h) : []; return L.find(s => s.id === id) || L.sort((a, b) => alike(b.url, u) - alike(a.url, u))[0] || null };
const plain = t => t.replace(/[\s,:(\[–—-]*\b(chapter|chap|ch|episode|ep)\b\.?\s*#?\d.*$/i, "").trim() || t;

/* ---------- covers: a small manga page in gilt on cloth, drawn from the name, its first letter in a bubble ---------- */
function cover(name) {
  let n = 7; for (const c of name) n = (n * 31 + c.codePointAt()) % 2147483647; n = n || 1; const r = () => (n = n * 48271 % 2147483647) / 2147483647; r(); r();
  const hue = Math.round(r() * 360), L = 16, R = 178, T = 18, B = 276, G = 6, cut = [.27 + r() * .12, .6 + r() * .12].map(v => T + (B - T) * v), rows = [[T, cut[0]], [cut[0] + G, cut[1]], [cut[1] + G, B]], P = [], two = Math.floor(r() * 3);
  rows.forEach(([a, b], i) => { if (i === two) { P.push([[L, a], [R, a], [R, b], [L, b]]); return } const m = L + (R - L) * (.36 + r() * .28), s = (r() - .5) * 26; P.push([[L, a], [m + s, a], [m - s, b], [L, b]], [[m + s + G, a], [R, a], [R, b], [m - s + G, b]]) });
  const dots = q => q.map(p => p.map(v => v.toFixed(1)).join()).join(" "), mid = q => [0, 1].map(k => q.reduce((a, p) => a + p[k], 0) / 4), size = q => Math.min(q[1][0] - q[0][0], q[2][0] - q[3][0]) * (q[2][1] - q[0][1]), by = [...P].sort((a, b) => size(b) - size(a)), big = by[0], rest = by.slice(1), g = draw("g");
  const dark = rest.splice(Math.floor(r() * rest.length), 1)[0], fast = rest.splice(Math.floor(r() * rest.length), 1)[0]; g.append(draw("polygon", { class: "dk", points: dots(dark) }));
  for (let i = 1; i < 12; i++) { const k = i / 12 * 2, [a, b, c, d] = fast, e = k < 1 ? [b[0] + (c[0] - b[0]) * k, b[1] + (c[1] - b[1]) * k] : [c[0] + (d[0] - c[0]) * (k - 1), c[1]], f = .34 + r() * .3; g.append(draw("path", { class: "fx", d: `M${a[0] + (e[0] - a[0]) * f} ${a[1] + (e[1] - a[1]) * f}L${e[0]} ${e[1]}` })) }
  for (const q of P) g.append(draw("polygon", { class: "pn", points: dots(q) }));
  const [x, y] = mid(big), w = Math.min(44, (big[1][0] - big[0][0]) * .36), h = Math.min(32, (big[2][1] - big[0][1]) * .38), side = r() < .5 ? -1 : 1; g.append(draw("ellipse", { class: "bb", cx: x, cy: y - 2, rx: w, ry: h }), draw("path", { class: "bb", d: `M${x + side * w * .2} ${y + h * .7}L${x + side * w * .75} ${y + h * 1.32}L${x + side * w * .62} ${y + h * .4}Z` }), draw("text", { x, y: y + 11 }, [...name.trim()][0]?.toUpperCase() ?? "?"));
  return draw("svg", { class: "cover", viewBox: "0 0 200 294", style: `--h:${hue}`, "aria-hidden": "true" }, draw("rect", { class: "cl", width: 200, height: 294, rx: 3 }), draw("rect", { class: "sp", x: 188, width: 12, height: 294, rx: 2 }), g);
}
const blank = () => draw("svg", { class: "cover new", viewBox: "0 0 200 294", "aria-hidden": "true" }, draw("rect", { x: 1, y: 1, width: 198, height: 292, rx: 3 }), draw("path", { d: "M100 125v44M78 147h44" }));

/* ---------- the sites ---------- */
const last = s => { const t = s.read ? tidy(s.read.title, s.read.url) : ""; return t && t !== s.name ? t : host(s.url) };
function sites() {
  const n = D.sites.length, list = D.list && n > 0; $("#t-sites").classList.toggle("row", !list); $("#row").hidden = $("#chosen").hidden = list; $("#all").hidden = !list; $("#b-view").hidden = !n || tab !== "sites"; $("#b-view use").setAttribute("href", list ? "#shelf" : "#list"); $("#b-view").setAttribute("aria-label", list ? "Show as covers" : "Show as a list");
  if (list) { $("#all").replaceChildren(...D.sites.map(s => el("li", { className: "item" }, el("button", { onclick: () => read(s) }, cover(s.name), el("span", {}, el("b", { textContent: s.name }), el("small", { textContent: last(s) }))), el("button", { className: "icon", "aria-label": "Edit " + s.name, onclick: () => about(s) }, icon("more"))))); return }
  const tile = (i, pic, name) => el("li", {}, el("button", { "aria-label": name, onclick: () => i !== at ? rest(i, true) : i < n ? read(D.sites[i]) : add() }, pic));
  $("#row").replaceChildren(...D.sites.map((s, i) => tile(i, cover(s.name), s.name)), tile(n, blank(), "Add a site")); rest(Math.min(at, n)); show();
}
const row = $("#row"), step = () => row.children[1] ? row.children[1].offsetLeft - row.children[0].offsetLeft : 1;
function rest(i, soft) { row.scrollTo({ left: i * step(), behavior: soft && !matchMedia("(prefers-reduced-motion:reduce)").matches ? "smooth" : "instant" }); tilt() }
/* covers beside the middle turn away; whichever is nearest is the chosen one */
function tilt() { if (row.hidden || !row.children.length) return; const x = row.scrollLeft / step(); [...row.children].forEach((e, i) => { const d = Math.max(-1, Math.min(1, i - x)); e.style.setProperty("--d", d.toFixed(3)); e.style.setProperty("--f", Math.abs(d).toFixed(3)) }); const i = Math.max(0, Math.min(D.sites.length, Math.round(x))); if (i !== at) { at = i; show(); tell({ do: "tick" }) } }
row.addEventListener("scroll", tilt, { passive: true }); addEventListener("resize", () => { if (tab === "sites" && !D.list) rest(at) });
function show() {
  const s = D.sites[at], n = D.sites.length; $("#about").hidden = !s;
  $("#title").textContent = s ? s.name : n ? "Add a site" : "Your sites go here"; $("#by").textContent = s ? last(s) : n ? "Any site where you read manga" : "Add the site where you read manga. It is saved on this iPhone, and the app reads it to you."; $("#go").textContent = s ? s.read ? "Continue" : "Open" : "Add a site"; $("#count").textContent = !s ? "" : n > 1 ? `${at + 1} of ${n} sites` : s.read ? "Read " + when(s.read.at) : "";
}
$("#go").onclick = () => { const s = D.sites[at]; s ? read(s) : add() }; $("#about").onclick = () => about(D.sites[at]); $("#b-add").onclick = () => add(); $("#b-view").onclick = () => { D.list = !D.list; save(); sites() };

/* what was read last, on every site */
function recent() {
  const L = D.recent, box = $("#t-recent"); if (!L.length) { box.replaceChildren(el("div", { className: "none" }, el("h2", { textContent: "Nothing read yet" }), el("p", { textContent: "Every chapter you listen to shows up here, so you can go back to it." }))); return }
  let sure = false; const clear = el("button", { className: "quiet", style: "width:100%;margin-top:22px", textContent: "Clear this list", onclick: () => { if (!sure) { sure = true; clear.textContent = "Tap again to clear it"; setTimeout(() => { sure = false; clear.textContent = "Clear this list" }, 4000); return } D.recent = []; for (const s of D.sites) delete s.read; save(); recent(); sites() } });
  box.replaceChildren(...L.map(r => el("div", { className: "item low" }, el("button", { onclick: () => { from = r.site ?? null; open_(r.url) } }, el("span", {}, el("b", { textContent: tidy(r.title, r.url) }), el("small", { textContent: `${siteOf(r.url, r.site)?.name ?? host(r.url)}, ${when(r.at)}` }))))), clear);
}
function go(t) { tab = t; for (const b of document.querySelectorAll("#tabs button")) b.dataset.tab === t ? b.setAttribute("aria-current", "page") : b.removeAttribute("aria-current"); for (const n of ["sites", "recent", "seek"]) $("#t-" + n).hidden = n !== t; $("#where").textContent = { sites: "Manga Live", recent: "Recent", seek: "Search" }[t]; $("#b-view").hidden = true; t === "sites" ? sites() : t === "recent" ? recent() : 0 }
for (const b of document.querySelectorAll("#tabs button")) b.onclick = () => go(b.dataset.tab);
$("#find").onsubmit = e => { e.preventDefault(); const q = $("#q").value.trim(); if (!q) { $("#q").focus(); return } $("#q").blur(); $("#q").value = ""; $("#find button").textContent = "Search"; from = null; open_(q) }; $("#q").oninput = e => { $("#find button").textContent = link(e.target.value) && e.target.value.includes(".") ? "Open" : "Search" };

/* ---------- sheets ---------- */
const sheet = $("#sheet"), shut = () => sheet.close();
function lay(what, ...k) { const box = $("#sheet .in"), top = sheet.open && sheet.dataset.what === what ? box.scrollTop : 0; sheet.dataset.what = what; box.replaceChildren(...k.filter(Boolean)); if (!sheet.open) { sheet.showModal(); sheet.focus() } box.scrollTop = top; hole() }
sheet.tabIndex = -1; sheet.onclose = () => { hole(); document.activeElement?.blur?.() }; $("#shut").onclick = shut;
const field = (id, name, a) => [el("label", { htmlFor: id, textContent: name }), el("input", { id, type: "text", autocomplete: "off", autocapitalize: "off", autocorrect: "off", spellcheck: false, maxLength: 2000, ...a })];
/* name and link of a site, new or changed; done(name, url) when both are right */
function form(s, press, done) {
  const wrong = el("p", { className: "wrong", role: "alert", hidden: true }), [ln, n] = field("f-name", "Name", { value: s.name ?? "", autocapitalize: "words", maxLength: 80, placeholder: "My manga site", enterKeyHint: "next" }), [lu, u] = field("f-url", "Link", { value: s.url ?? "", inputMode: "url", placeholder: "example.com/manga", enterKeyHint: "done" });
  const bad = t => { wrong.textContent = t; wrong.hidden = false; u.setAttribute("aria-invalid", "true"); u.focus() }; u.oninput = () => { wrong.hidden = true; u.removeAttribute("aria-invalid") };
  return el("form", { action: "#", noValidate: true, onsubmit: e => { e.preventDefault(); const x = link(u.value); if (!x) { bad(u.value.trim() ? "This isn’t a link. It should look like example.com/manga" : "Paste the site’s link here."); return } const twin = D.sites.find(o => o.url === x && o.id !== s.id); if (twin) { bad(`You already saved this link as “${twin.name}”.`); return } document.activeElement?.blur(); done(n.value.trim() || host(x), x) } }, ...(s.first === "url" ? [lu, u, wrong, ln, n] : [ln, n, lu, u, wrong]), el("button", { className: "main", type: "submit", textContent: press }));
}
function add(s = {}, here) {
  lay("add", el("h2", { textContent: here ? "Save this site" : "Add a site" }), el("p", { className: "help", textContent: here ? "It will be on your shelf. Change the name if you like." : "Paste the link of the site, or of one manga on it." }), form({ first: "url", ...s }, "Save", (name, url) => {
    const x = { id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6), name, url }; D.sites.unshift(x); at = 0; if (here) from = x.id; save(); shut(); sites(); if (!here) go("sites"); marks(); note(`${name} is saved.`)
  }));
}
function about(s) {
  if (!s) return; let sure = false; const inside = !$("#read").hidden, L = D.recent.filter(r => siteOf(r.url, r.site) === s).slice(0, 5);
  const gone = el("button", { className: "quiet", textContent: "Remove this site", onclick: () => { if (!sure) { sure = true; gone.textContent = "Tap again to remove it"; setTimeout(() => { sure = false; gone.textContent = "Remove this site" }, 4000); return } D.sites = D.sites.filter(o => o !== s); at = Math.max(0, Math.min(at, D.sites.length - 1)); save(); shut(); sites(); marks(); note(`${s.name} is removed.`) } });
  lay("about", el("div", { className: "head" }, cover(s.name), el("div", {}, el("h2", { textContent: s.name }), el("p", { textContent: host(s.url) }))),
    inside ? null : el("button", { className: "main", textContent: s.read ? "Continue" : "Open", onclick: () => { shut(); read(s) } }), s.read || inside ? el("button", { className: "quiet", textContent: "Open the saved link", onclick: () => { shut(); from = s.id; open_(s.url) } }) : null, inside && S.address !== s.url ? el("button", { className: "quiet", textContent: "Save this page as its own", onclick: () => add({ name: plain(tidy(S.title, S.address)).slice(0, 80), url: S.address }, true) }) : null,
    L.length ? el("h3", { textContent: "Read here" }) : null, ...L.map(r => el("div", { className: "item low" }, el("button", { onclick: () => { shut(); from = s.id; open_(r.url) } }, el("span", {}, el("b", { textContent: tidy(r.title, r.url) }), el("small", { textContent: when(r.at) }))))),
    el("h3", { textContent: "Change it" }), form(s, "Save changes", (name, url) => { if (url !== s.url && home(url) !== home(s.url)) delete s.read; s.name = name; s.url = url; save(); shut(); sites(); marks(); note("Saved.") }),
    D.sites[0] !== s ? el("button", { className: "quiet", textContent: "Move to the front", onclick: () => { D.sites = [s, ...D.sites.filter(o => o !== s)]; at = 0; save(); shut(); sites(); note(`${s.name} is first now.`) } }) : null, gone);
}
/* the address of the page that is open */
function page() {
  const [l, u] = field("f-go", "Link, or a name to search", { value: S.address, inputMode: "web-search", enterKeyHint: "go" }); u.onfocus = () => u.select();
  lay("page", el("h2", { textContent: tidy(S.title, S.address) || "This page" }), el("form", { action: "#", onsubmit: e => { e.preventDefault(); if (!u.value.trim()) return; u.blur(); shut(); open_(u.value.trim()) } }, l, u, el("button", { className: "main", type: "submit", textContent: "Open" })), el("button", { className: "quiet", textContent: "Load this page again", onclick: () => { shut(); tell({ do: "reload" }) } }));
}
const SPEED = [["Slow", .44], ["Normal", .5], ["Quick", .54], ["Fast", .58]], pace = () => SPEED.reduce((a, b) => Math.abs(b[1] - S.speed) < Math.abs(a[1] - S.speed) ? b : a), speed = v => { S.speed = v; tell({ do: "speed", to: v }); $("#b-speed").textContent = pace()[0] };
const radios = (cls, label, L) => el("div", { className: cls, role: "radiogroup", "aria-label": label }, ...L.map(([now, act, ...k]) => { const b = el("button", { type: "button", role: "radio", onclick: () => { act(); for (const o of b.parentNode.children) o.setAttribute("aria-checked", o === b) } }, ...k); b.setAttribute("aria-checked", now); return b }));
const toggle = (name, say, on, act) => { const i = el("input", { type: "checkbox", checked: on, onchange: () => act(i.checked) }); i.setAttribute("role", "switch"); return el("label", { className: "switch" }, el("span", {}, name, el("small", { textContent: say })), i, el("i")) };
function settings(all) {
  if (sheet.dataset.what !== "settings" || !sheet.open) tell({ do: "more" }); const V = more.voices || [], many = V.length > 5 && all !== true, mine = V.findIndex(v => v.id === more.voice), list = many ? V.filter((v, i) => i < 4 || i === mine) : V;
  const voices = radios("", "Voice", [["", "Best on this iPhone", more.best ? "Now: " + more.best : "Picks the best one by itself"], ...list.map(v => [v.id, v.name, v.say])].map(([id, name, say]) => [(more.voice || "") === id, () => { more.voice = id; tell({ do: "voice", id }) }, el("span", {}, el("b", { textContent: name }), el("small", { textContent: say })), el("i")])); voices.id = "voices"; for (const b of voices.children) b.className = "voice";
  const copy = el("button", { className: "quiet", textContent: "Copy", onclick: () => { tell({ do: "copy" }); copy.textContent = "Copied" } });
  lay("settings", el("h2", { textContent: "Settings" }), el("h3", { textContent: "Look", style: "margin-top:14px" }), radios("lk", "Look", Object.entries(LOOKS).map(([n, o]) => [n === D.look, () => { look(n); save() }, el("span", { className: `lk-page lk-${n}` }, el("i", { style: "width:62%" }), el("i", { className: "said", style: "width:88%" }), el("i", { style: "width:74%" })), el("b", { textContent: o.name }), el("small", { textContent: o.say })])),
    el("h3", { textContent: "Speed" }), radios("seg", "Speed", SPEED.map(([n, v]) => [pace()[0] === n, () => speed(v), n])),
    el("h3", { textContent: "Voice" }), voices, many && V.length > list.length ? el("button", { className: "quiet", style: "margin:0 0 14px", textContent: `Show all ${V.length} voices`, onclick: () => settings(true) }) : null, el("p", { className: "help", textContent: "Tap a voice to hear it. Better ones are free: open iPhone Settings, Accessibility, Read & Speak, Voices, English, and download one marked Enhanced or Premium." }),
    el("h3", { textContent: "While it reads" }), toggle("Show the words below", "The sentence in bigger letters, over the buttons", D.words, v => { D.words = v; save(); bars() }), toggle("Number every bubble", "Shows what it found and the order it reads in", !!more.boxes, v => { more.boxes = v; tell({ do: "boxes", on: v }) }),
    el("h3", { textContent: "How it runs" }), el("p", { className: "help", textContent: "If something goes wrong, copy this and paste it into the chat with Claude. Only times and counts, nothing of what you read." }), el("div", { id: "report", textContent: more.report || "Nothing read yet." }), copy);
}
$("#b-set").onclick = $("#b-set2").onclick = settings;

/* ---------- the reading screen ---------- */
function screen_(reading) { $("#house").hidden = reading; $("#read").hidden = !reading; document.documentElement.classList.toggle("reading", reading); hole() }
function read(s) { from = s.id; open_(s.read?.url ?? s.url) }
function open_(t) { S.title = S.address = S.trouble = ""; S.loading = true; screen_(true); bars(); tell({ do: "open", text: t }) }
/* where the website may show, and whether a finger there is meant for it */
function hole() { const r = $("#hole").getBoundingClientRect(), on = !$("#read").hidden; tell({ do: "hole", x: r.x, y: r.y, w: r.width, h: r.height, on, touch: on && !sheet.open && $("#oops").hidden }) }
new ResizeObserver(hole).observe($("#hole"));
$("#b-home").onclick = () => { tell({ do: "close" }); screen_(false); go(tab === "seek" ? "sites" : tab); const i = D.sites.findIndex(s => s.id === from); if (tab === "sites" && !D.list && i >= 0) { at = i; rest(i); show() } }; $("#b-back").onclick = () => tell({ do: "back" }); $("#b-page").onclick = page; $("#oops button").onclick = () => tell({ do: "reload" });
$("#b-mark").onclick = () => { const s = siteOf(S.address); s ? about(s) : web(S.address) ? add({ name: plain(tidy(S.title, S.address)).slice(0, 80), url: S.address, first: "name" }, true) : note("Open a site first, then save it.") };
$("#b-play").onclick = () => tell({ do: "play" }); $("#b-prev").onclick = () => tell({ do: "skip", by: -1 }); $("#b-next").onclick = () => tell({ do: "skip", by: 1 }); $("#b-speed").onclick = () => speed(SPEED[(SPEED.indexOf(pace()) + 1) % SPEED.length][1]); $("#b-right").onclick = () => { tell({ do: "right", on: !S.right }); note(S.right ? "Reads from left to right, like comics and webtoons." : "Reads from right to left, like manga.") };
function marks() { const s = siteOf(S.address); $("#b-mark").setAttribute("aria-pressed", !!s); $("#b-mark").setAttribute("aria-label", s ? "Saved site" : "Save this site") }
let told = "", place = "";
function bars() {
  const on = S.state === "reading" || S.state === "paused", going = S.state === "reading" || S.state === "busy"; $("#b-page span").textContent = S.address || S.title ? tidy(S.title, S.address) : "Loading…"; $("#b-back").hidden = !S.back; $("#load").hidden = !S.loading; marks();
  if ($("#oops").hidden === !!S.trouble) { $("#oops").hidden = !S.trouble; hole() } $("#oops p").textContent = S.trouble || "";
  $("#read").classList.toggle("busy", S.state === "busy"); $("#b-play use").setAttribute("href", going ? "#pause" : "#play"); $("#b-play").setAttribute("aria-label", going ? "Pause" : "Read"); $("#b-play").disabled = !S.loaded || !!S.trouble; $("#b-prev").disabled = $("#b-next").disabled = !on; $("#b-speed").textContent = pace()[0]; $("#b-right").classList.toggle("ltr", !S.right); $("#b-right").setAttribute("aria-label", S.right ? "Reads right to left. Change to left to right" : "Reads left to right. Change to right to left");
  $("#no").textContent = S.state !== "idle" && S.pages ? `${S.page} / ${S.pages}` : ""; $("#far i").style.scale = `${S.pages && S.state !== "idle" ? S.page / S.pages : 0} 1`;
  /* the sentence: one line at a time, always the one with the spoken word */
  const p = $("#line"), box = p.firstElementChild, text = on && D.words ? S.line : ""; p.classList.toggle("text", !!text);
  if (!text) { told = ""; box.style.translate = "none"; box.textContent = S.status || (!S.loaded ? "Getting ready…" : S.state === "idle" ? "Open a chapter, then press play." : S.state === "paused" ? "Paused" : ""); return }
  if (text !== told) { told = text; box.replaceChildren(...text.split(" ").flatMap(w => [el("em", { textContent: w }), " "])); box.style.translate = "none" }
  const W = box.children; for (let i = 0; i < W.length; i++) W[i].className = i < S.word ? "was" : i === S.word ? "on" : ""; const w = W[Math.max(0, S.word)]; if (w) { const y = Math.max(0, w.offsetTop - W[0].offsetTop), high = p.clientHeight; box.style.translate = `0 -${high > 40 ? Math.max(0, Math.min(y - 26, box.scrollHeight - high)) : y}px` }
}
/* a chapter counts as read when the voice is on it */
function keep() { if (S.state !== "reading" || !web(S.address) || place === S.address + S.title) return; place = S.address + S.title; const s = siteOf(S.address), r = { url: S.address, title: S.title, at: Date.now(), site: s?.id }; D.recent = [r, ...D.recent.filter(o => o.url !== r.url)].slice(0, 60); if (s) { s.read = r; from = s.id } save() }

window.app = {
  start(q) { try { const d = JSON.parse(q.saved || "{}"); D = { ...D, ...d, sites: (d.sites || []).filter(s => s && s.id && web(s.url)), recent: (d.recent || []).filter(r => r && web(r.url)) } } catch {} Object.assign(S, q.state); look(D.look); screen_(!!q.reading); go("sites"); bars(); if (q.settings) settings() },
  state(s) { S = { ...S, ...s }; if ($("#read").hidden) return; bars(); keep() },
  more(m) { more = m; if (sheet.open && sheet.dataset.what === "settings") settings() }
};
tell({ do: "ready" });
