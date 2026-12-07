"use strict";
const view = document.getElementById("view"), q = document.getElementById("q"), toast = document.getElementById("toast");
let jobs = [], turn = 0, watching = null, shown = null;

function el(tag, props, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {}))
    if (k === "class") e.className = v; else if (k.startsWith("on")) e.addEventListener(k.slice(2), v); else if (v !== null && v !== undefined && v !== false) e.setAttribute(k, v);
  for (const c of kids.flat(9)) if (c !== null && c !== undefined && c !== false) e.append(c);
  return e;
}
async function get(path) { const r = await fetch(path, {cache: "no-store"}); if (!r.ok) throw Error("Hangar couldn't load this."); return r.json(); }
async function ask(what, id) {
  const r = await fetch("api/do", {method: "POST", headers: {"Content-Type": "application/json"}, body: JSON.stringify({what, id: id || ""})});
  if (!r.ok) return say("That didn't work. Try again.");
  watch();
}
let toastTimer;
function say(t) { toast.textContent = t; toast.hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => toast.hidden = true, 6000); }

const colors = ["#2b5bc4", "#a23b72", "#2e7d4f", "#b4541a", "#6a4bb8", "#1f7a8c", "#8c3b3b", "#4d6b1f"];
function icon(a) {
  if (a.icon) return el("img", {class: "icon", src: "icon?id=" + encodeURIComponent(a.id), alt: "", loading: "lazy"});
  const d = el("div", {class: "icon letter", "aria-hidden": "true"}, a.name[0].toUpperCase());
  d.style.background = colors[[...a.id].reduce((n, c) => n + c.charCodeAt(0), 0) % colors.length];
  return d;
}
const link = a => "#/app/" + encodeURIComponent(a.id);
const tile = a => el("a", {class: "app", href: link(a)}, icon(a), el("div", {}, el("b", {}, a.name), el("span", {}, a.summary || a.by), a.installed ? el("em", {}, "Installed") : a.kind === "gentoo" ? el("em", {}, "Gentoo package") : null));
const grid = apps => el("div", {class: "grid"}, apps.map(tile));
const jobFor = id => jobs.findLast(j => j.app === id && (j.state === "waiting" || j.state === "working"));
const size = n => n > 1e9 ? (n / 1e9).toFixed(1) + " GB" : n > 1e6 ? Math.round(n / 1e6) + " MB" : Math.max(1, Math.round(n / 1e3)) + " KB";

const pages = {
  async ""() {
    const h = await get("api/home");
    if (!h.counts.flatpak && !h.counts.gentoo) return [el("h1", {}, "Getting the list of apps"), el("p", {class: "note"}, "This takes a minute the first time, and needs the internet."), setTimeout(() => location.hash.length < 3 && draw(), 5000) && null];
    return [el("h1", {}, "Discover"),
      el("div", {class: "hero"}, h.hero.map(a => el("a", {href: link(a)}, el("img", {class: "shot", src: a.picture, alt: ""}), el("div", {class: "app"}, icon(a), el("div", {}, el("b", {}, a.name), el("span", {}, a.summary)))))),
      h.rows.filter(r => r.apps.length).map(r => [el("h2", {}, r.title, r.category && el("a", {href: "#/category/" + r.category}, "See all")), grid(r.apps)]),
      el("p", {class: "note"}, `${h.counts.flatpak.toLocaleString()} Flatpak apps and ${h.counts.gentoo.toLocaleString()} Gentoo packages. Search to find Gentoo packages.`)];
  },
  async categories() { const h = await get("api/home"); return [el("h1", {}, "Categories"), el("div", {class: "chips"}, Object.entries(h.categories).map(([k, v]) => el("a", {href: "#/category/" + k}, v)))]; },
  async category(id) { const c = await get("api/category?id=" + encodeURIComponent(id)); return [el("h1", {}, c.title), grid(c.apps)]; },
  async search(t) { const s = await get("api/search?q=" + encodeURIComponent(t)); return [el("h1", {}, s.apps.length ? `Results for “${t}”` : `Nothing found for “${t}”`), grid(s.apps)]; },
  async mine() { const m = await get("api/mine"); return [el("h1", {}, "My apps"), m.apps.length ? grid(m.apps) : el("p", {class: "note"}, "Apps you get will show up here.")]; },
  async updates() {
    const u = await get("api/updates"), rows = [];
    const line = (id, name, n, about) => { const j = jobFor(id); rows.push(el("div", {class: "row"}, el("div", {}, el("b", {}, name), el("p", {}, j ? j.note : about), j && progress(j)), id === "restart" ? null : el("button", {disabled: j, onclick: () => ask("update", id)}, j ? "Updating" : "Update"))); };
    if ((u.flatpak || []).length) line("flatpak", "Flatpak apps", 0, u.flatpak.length === 1 ? u.flatpak[0].id : u.flatpak.length + " updates");
    for (const g of u.groups || []) line(g.id, g.name, 0, g.about);
    const busy = jobFor("look");
    return [el("h1", {}, "Updates"), rows.length ? rows : el("p", {class: "note"}, busy ? "" : u.at ? "Everything is up to date." : "Hangar hasn't looked for updates yet."),
      busy && el("p", {class: "note"}, busy.note + "…"),
      el("p", {}, el("button", {class: "soft", disabled: busy, onclick: () => ask("look")}, busy ? "Looking…" : "Look for updates")),
      u.at && el("p", {class: "note"}, "Last looked " + new Date(u.at * 1000).toLocaleString()),
      jobs.filter(j => j.state === "failed").slice(-3).map(j => el("div", {class: "row"}, el("div", {}, el("b", {}, j.name), el("p", {class: "bad"}, j.note))))];
  },
  async app(id) {
    const a = await get("api/app?id=" + encodeURIComponent(id)), j = jobFor(id), failed = jobs.findLast(x => x.app === id);
    const act = el("div", {class: "act"});
    if (j) act.append(el("div", {}, el("p", {}, j.note), progress(j)));
    else if (a.installed) act.append(...(a.open ? [el("button", {onclick: () => window.open(a.open)}, "Open")] : []), a.removable ? el("button", {class: "soft", onclick: () => ask("remove", id)}, "Remove") : el("button", {class: "soft", disabled: true}, "Part of Foxbat"));
    else act.append(el("button", {onclick: e => a.kind === "gentoo" ? check(a, act, e.target) : ask("install", id)}, "Install"));
    if (failed && failed.state === "failed") act.append(el("p", {class: "bad"}, failed.note));
    const list = [];
    for (const p of a.about || []) {
      if (!p.item) list.push(el("p", {}, p.text));
      else { if (list.at(-1)?.tagName !== "UL") list.push(el("ul", {})); list.at(-1).append(el("li", {}, p.text)); }
    }
    const fact = (t, v) => v ? el("div", {}, el("b", {}, v), t) : null;
    return [el("div", {class: "top"}, icon(a), el("div", {}, el("h1", {}, a.name), el("p", {}, a.by, a.checked && el("span", {class: "tag"}, "  ✓ Verified"))), act),
      el("div", {class: "facts"}, fact("Version", a.have || a.version), fact("From", a.kind === "flatpak" ? "Flathub" : "Gentoo"), fact("Download", a.size && size(a.size)), fact("License", (a.license || "").slice(0, 40))),
      a.pictures?.length ? el("div", {class: "shots"}, a.pictures.map(p => el("img", {src: p, alt: "", loading: "lazy"}))) : null,
      el("div", {class: "about"}, el("h2", {}, a.summary), list, a.home && a.home.startsWith("https://") && el("p", {}, el("a", {href: a.home, target: "_blank", rel: "noreferrer"}, "Website")))];
  },
};
function progress(j) { const i = el("i"); i.style.width = j.percent + "%"; return el("div", {class: "bar"}, i); }
async function check(a, act, button) {
  button.disabled = true; button.textContent = "Checking…";
  try {
    const p = await get("api/plan?id=" + encodeURIComponent(a.id));
    if (p.ok && !p.build.length) return ask("install", a.id);
    act.replaceChildren(p.ok ? el("div", {}, el("p", {}, `${p.build.length} of ${p.build.length + p.ready.length} parts must be built on this computer, which can take a while.`), el("button", {onclick: () => ask("install", a.id)}, "Install anyway")) : el("p", {class: "bad"}, p.why));
  } catch (e) { say(e.message); draw(); }
}
async function draw(keep) {
  const [, page = "", ...rest] = location.hash.split("/"), mine = ++turn, arg = decodeURIComponent(rest.join("/"));
  document.querySelectorAll("nav a").forEach(n => n.classList.toggle("on", n.dataset.nav === (page === "category" ? "categories" : page)));
  try {
    const kids = await (pages[page] || pages[""])(arg);
    if (mine !== turn) return;
    const at = view.scrollTop;
    view.replaceChildren(...kids.flat(9).filter(k => k instanceof Node));
    view.scrollTop = keep ? at : 0;
  } catch (e) { if (mine === turn) view.replaceChildren(el("p", {class: "note"}, e.message)); }
}
async function poll() {
  let old = jobs;
  try { jobs = (await get("api/jobs")).jobs; } catch { return; }
  for (const j of jobs) { const was = old.find(o => o.id === j.id); if (was && was.state !== j.state && j.what !== "look") { if (j.state === "done") say(j.name + (j.what === "remove" ? " was removed" : j.what === "install" ? " is installed. Open it here now, or from the launcher the next time you sign in." : " is up to date")); if (j.state === "failed") say(j.name + ": " + j.note); } }
  const state = JSON.stringify(jobs.map(j => [j.id, j.state, j.percent, j.note]));
  if (state !== shown) { shown = state; if (/^#\/(app|updates)/.test(location.hash) || (location.hash.length < 3 && jobs.some(j => j.what === "look" && j.state === "done") && old.some(j => j.what === "look" && j.state !== "done"))) draw(true); }
  if (!jobs.some(j => j.state === "waiting" || j.state === "working")) { clearInterval(watching); watching = null; badge(); }
}
function watch() { if (!watching) watching = setInterval(poll, 1000); poll(); }
async function badge() { try { const u = await get("api/updates"), n = (u.flatpak || []).length + (u.groups || []).reduce((s, g) => s + (g.count || 1), 0), b = document.getElementById("badge"); b.hidden = !n; b.textContent = n; } catch {} }
let typing;
q.addEventListener("input", () => { clearTimeout(typing); typing = setTimeout(() => q.value.trim() && (location.hash = "#/search/" + encodeURIComponent(q.value.trim())), 250); });
document.getElementById("find").addEventListener("submit", e => { e.preventDefault(); if (q.value.trim()) location.hash = "#/search/" + encodeURIComponent(q.value.trim()); });
addEventListener("hashchange", () => draw());
draw(); watch(); badge();
