"use strict";
const q = document.getElementById("q");
let turn = 0;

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

const WAYS = {
  flathub: {name: "Flathub", verb: "Install", about: "The developers' version, kept apart from the rest of the system. Usually the newest."},
  binary: {name: "Gentoo, ready-made", verb: "Install", about: "Part of the system, and built by Gentoo. Takes the least space."},
  compile: {name: "Gentoo, built here", verb: "Compile", about: "Compiled on this computer, for this computer. Small apps take minutes; big ones can take hours."},
};
const pages = {
  async ""() {
    const h = await get("api/home");
    if (!h.counts.flatpak) return [el("h1", {}, "Getting the list of apps"), el("p", {class: "note"}, "This takes a minute the first time, and needs the internet."), setTimeout(() => location.hash.length < 3 && draw(), 5000) && null];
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
    const a = await get("api/app?id=" + encodeURIComponent(id));
    const act = el("div", {class: "act"}), busy = a.ways.map(w => jobFor(w.id)).find(Boolean), in_ = a.ways.find(w => w.installed);
    const start = (w, box, b) => w.how === "flathub" ? ask("install", w.id, "flathub") : check(w, box, b);
    if (busy) act.append(el("div", {}, el("p", {}, busy.note), progress(busy)));
    else if (in_) act.append(...(in_.open ? [el("button", {onclick: () => window.open(in_.open)}, "Open")] : []), in_.removable ? el("button", {class: "soft", onclick: () => ask("remove", in_.id)}, "Remove") : el("button", {class: "soft", disabled: true}, "Part of Foxbat"));
    else if (a.ways.length) act.append(el("button", {onclick: e => start(a.ways[0], act, e.target)}, WAYS[a.ways[0].how].verb));
    const failed = jobs.findLast(x => a.ways.some(w => w.id === x.app));
    if (failed && failed.state === "failed") act.append(el("p", {class: "bad"}, failed.note));
    const choices = a.ways.map(w => {
      const box = el("div", {class: "way-act"}), other = a.ways.some(x => x !== w && x.id === w.id && x.installed);
      if (w.installed) { box.append(el("span", {class: "tag"}, "✓ Installed")); if (w.removable && w !== in_) box.append(el("button", {class: "soft", disabled: busy, onclick: () => ask("remove", w.id)}, "Remove")); }
      else box.append(el("button", {class: "soft", disabled: busy, onclick: e => start(w, box, e.target)}, other ? "Switch to this" : WAYS[w.how].verb));
      return el("div", {class: "row"}, el("div", {}, el("b", {}, WAYS[w.how].name), el("p", {}, WAYS[w.how].about), el("p", {}, [w.version && "Version " + w.version, w.size && size(w.size) + " to download"].filter(Boolean).join(" · "))), box);
    });
    const list = [];
    for (const p of a.about || []) {
      if (!p.item) list.push(el("p", {}, p.text));
      else { if (list.at(-1)?.tagName !== "UL") list.push(el("ul", {})); list.at(-1).append(el("li", {}, p.text)); }
    }
    const fact = (t, v) => v ? el("div", {}, el("b", {}, v), t) : null;
    return [el("div", {class: "top"}, icon(a), el("div", {}, el("h1", {}, a.name), el("p", {}, a.by, a.checked && el("span", {class: "tag"}, "  ✓ Verified"))), act),
      el("div", {class: "facts"}, fact("Version", a.ways[0]?.version || a.version), fact("From", a.ways[0]?.how === "flathub" ? "Flathub" : "Gentoo"), fact("Download", a.size && size(a.size)), fact("License", (a.license || "").slice(0, 40))),
      choices.length ? [el("h2", {}, choices.length > 1 ? "Choose how to get it" : "How you get it"), el("div", {class: "ways"}, choices)] : null,
      a.pictures?.length ? el("div", {class: "shots"}, a.pictures.map(p => el("img", {src: p, alt: "", loading: "lazy"}))) : null,
      el("div", {class: "about"}, el("h2", {}, a.summary), list, a.home && a.home.startsWith("https://") && el("p", {}, el("a", {href: a.home, target: "_blank", rel: "noreferrer"}, "Website")))];
  },
};
async function check(w, box, button) {
  button.disabled = true; button.textContent = "Checking…";
  const go = () => ask("install", w.id, w.how);
  try {
    const p = await get(`api/plan?id=${encodeURIComponent(w.id)}&how=${w.how}`), n = p.ok && p.build.length;
    if (p.ok && (!n || (w.how === "compile" && n === 1))) return go();
    box.replaceChildren(p.ok ? el("div", {}, el("p", {}, `${n} of ${n + p.ready.length} parts must be built on this computer, which can take a while.`), el("button", {onclick: go}, w.how === "compile" ? "Compile" : "Install anyway")) : el("p", {class: "bad"}, p.why));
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
  for (const j of jobs) { const was = old.find(o => o.id === j.id); if (was && was.state !== j.state && j.what !== "look") { if (j.state === "done") say(j.name + (j.what === "remove" ? " was removed" : j.what === "install" ? " is installed. You can open it here or from the launcher." : " is up to date")); if (j.state === "failed") say(j.name + ": " + j.note); } }
  const state = JSON.stringify(jobs.map(j => [j.id, j.state, j.percent, j.note]));
  if (state !== shown) { shown = state; if (/^#\/(app|updates)/.test(location.hash) || (location.hash.length < 3 && jobs.some(j => j.what === "look" && j.state === "done") && old.some(j => j.what === "look" && j.state !== "done"))) draw(true); }
  if (!jobs.some(j => j.state === "waiting" || j.state === "working")) { clearInterval(watching); watching = null; badge(); }
}
async function badge() { try { const u = await get("api/updates"), n = (u.flatpak || []).length + (u.groups || []).reduce((s, g) => s + (g.count || 1), 0), b = document.getElementById("badge"); b.hidden = !n; b.textContent = n; } catch {} }
let typing;
q.addEventListener("input", () => { clearTimeout(typing); typing = setTimeout(() => q.value.trim() && (location.hash = "#/search/" + encodeURIComponent(q.value.trim())), 250); });
document.getElementById("find").addEventListener("submit", e => { e.preventDefault(); if (q.value.trim()) location.hash = "#/search/" + encodeURIComponent(q.value.trim()); });
addEventListener("hashchange", () => draw());
draw(); watch(); badge();
