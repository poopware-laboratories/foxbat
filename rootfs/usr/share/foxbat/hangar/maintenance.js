"use strict";
let sys = null, ups = {}, finished = new Set(), first = true;

const row = (title, about, ...buttons) => el("div", {class: "row"}, el("div", {}, el("b", {}, title), [about].flat().map(a => a instanceof Node ? a : a && el("p", {}, a))), buttons);
const button = (text, act, off, soft = true) => el("button", {class: soft ? "soft" : null, disabled: off, onclick: act}, text);
const working = (...whats) => jobs.findLast(j => whats.includes(j.what) && (j.state === "waiting" || j.state === "working"));
const part = (title, about, ...rows) => el("section", {}, el("h2", {}, title), about && el("p", {class: "note"}, about), rows);
const doing = j => [j.note, progress(j)];
const gb = n => (n / 1e9).toFixed(0) + " GB";

function updates() {
  const groups = [...(ups.groups || [])], rows = [], look = working("look"), busy = working("update");
  if ((ups.flatpak || []).length) groups.unshift({id: "flatpak", name: "Flatpak apps", about: ups.flatpak.length + (ups.flatpak.length === 1 ? " update" : " updates")});
  for (const g of groups) {
    const j = jobFor(g.id);
    rows.push(g.id === "restart" ? row(g.name, g.about, button("Restart", restart)) : row(g.name, j ? doing(j) : g.about, button(j ? "Updating" : "Update", () => ask("update", g.id), j)));
  }
  for (const p of ups.problems || []) rows.push(row("Couldn't look for updates: " + p.id, el("p", {class: "bad"}, p.problem.slice(0, 200))));
  if (!rows.length) rows.push(row(look ? "Looking for updates" : ups.at ? "Everything is up to date" : "Not looked yet", look ? doing(look) : ups.at && "Last looked " + new Date(ups.at * 1000).toLocaleString(), button("Look again", () => ask("look"), look)));
  // ChromiumOS is a big download, so it's only updated on its own.
  const all = groups.filter(g => !["restart", "chromiumos"].includes(g.id));
  return part("Updates", null, rows, groups.length > 0 && el("div", {class: "more"}, all.length > 1 && button("Update all" + (all.length < groups.length ? " except ChromiumOS" : ""), async () => { for (const g of all) await ask("update", g.id); }, busy, false), button("Look again", () => ask("look"), look)));
}

function kernel() {
  const k = sys.kernel || {}, rows = [], busy = working("kernel-build", "kernel-use", "kernel-remove");
  if (!k.running) return part("Kernel", "Foxbat couldn't find out about its kernel.");
  if (!k.can) return part("Kernel", null, row("Linux " + k.running, "This computer's start-up menu isn't Foxbat's, so its kernel can't be changed here."));
  for (const r of k.kernels) {
    const tags = [r === k.running && "Running now", r === k.next && "Tried at the next restart", r === k.default && r !== k.running && "Usual"].filter(Boolean);
    const buttons = [];
    if (r === k.next) buttons.push(button("Restart", restart, busy, false));
    else if (r !== k.default || (k.next && r !== k.next)) buttons.push(button(r === k.default ? "Keep this" : "Use", () => ask("kernel-use", r), busy));
    if (![k.running, k.default, k.next].includes(r)) buttons.push(button("Remove", () => ask("kernel-remove", r), busy));
    rows.push(row("Linux " + r, tags.join(" · ") || "On this computer", buttons));
  }
  for (const a of k.available) {
    const j = jobFor("kernel-build:" + a.version);
    rows.push(row("Linux " + a.version, j ? doing(j) : a.stable ? "Not on this computer" : "Not on this computer · Gentoo is still testing it", button(j ? "Building" : "Build", () => ask("kernel-build", a.version), busy)));
  }
  return part("Kernel", "A new kernel is tried once. If the desktop doesn't come up, turn the computer off and on to get the old one back. Building one takes from ten minutes to a few hours.", rows);
}

function checkup() {
  const d = sys.doctor || {}, bad = (d.checks || []).filter(c => c.problem && c.id !== "settings"), busy = working("fix");
  const rows = [bad.length ? bad.map(c => row(c.name, el("p", {class: "bad"}, c.problem))) : row("No problems found", "Checked: " + (d.checks || []).map(c => c.name).join(", "), button("Look again", reload))];
  if (bad.length) rows.push(busy ? row("Repairing", doing(busy)) : el("div", {class: "more"}, bad.some(c => c.fix) && button("Repair", () => ask("fix"), false, false), button("Look again", reload)));
  for (const c of d.configs || []) {
    const name = c.replace(/\._cfg\d{4}_/, "");
    rows.push(row(name, "An update brought new settings. Yours are still in use.", button("Keep mine", () => ask("settings", c, "old")), button("Use new", () => ask("settings", c, "new"))));
  }
  return part("Check-up", null, rows);
}

function space() {
  const j = working("clean");
  return part("Space", null, row(`${gb(sys.free)} free of ${gb(sys.total)}`, j ? doing(j) : "Cleaning up deletes downloads and build leftovers. Your files and apps stay.", button(j ? "Cleaning" : "Clean up", () => ask("clean"), j)));
}

function tune() {
  const t = sys.tune || {}, j = working("tune", "untune");
  if (!t.settings) return null;
  const about = [t.cpu, t.cores + " cores", gb(t.memory) + " of memory", ...t.gpus.map(g => g + " graphics")].join(" · ");
  return part(["Tuning ", el("span", {class: "pill"}, "Experimental")], "Writes make.conf, Gentoo's build settings, to suit this computer. It only matters for apps that are compiled here.",
    row(t.current ? "Tuned for this computer" : t.applied ? "This computer has changed" : "Not tuned", j ? doing(j) : about, t.applied && button("Undo", () => ask("untune"), j), !t.current && button(t.applied ? "Tune again" : "Tune", () => ask("tune"), j, false)),
    el("details", {}, el("summary", {}, "What it sets"), el("dl", {}, t.settings.map(s => [el("dt", {}, `${s.name}="${s.value}"`), el("dd", {}, s.why)]))));
}

async function restart() {
  if (!confirm("Restart now? Anything you haven't saved will be lost.")) return;
  const r = await ask("restart");
  if (r && r.busy) say("Something is still being installed. Restart when it's done.");
}

function draw() {
  if (!sys) return;
  const at = view.scrollTop, open = view.querySelector("details")?.open;
  view.replaceChildren(...[el("h1", {}, "Maintenance"), el("p", {class: "note"}, `Foxbat ${sys.version} · Linux ${sys.kernel?.running || ""}`), updates(), kernel(), checkup(), space(), tune()].filter(Boolean));
  if (open) view.querySelector("details").open = true;
  view.scrollTop = at;
}
async function reload() {
  try { [sys, ups] = await Promise.all([get("api/system"), get("api/updates")]); draw(); } catch (e) { if (!sys) view.replaceChildren(el("p", {class: "note"}, e.message)); else say(e.message); }
}
async function poll() {
  try { jobs = (await get("api/jobs")).jobs; } catch { return; }
  let news = false;
  for (const j of jobs) if (["done", "failed"].includes(j.state) && !finished.has(j.id)) {
    finished.add(j.id);
    if (first) continue;
    news = true;
    if (j.state === "failed") say(j.name + ": " + j.note); else if (j.what !== "look") say(j.result || "Done");
  }
  first = false;
  const state = JSON.stringify(jobs.map(j => [j.id, j.state, j.percent, j.note]));
  if (news) await reload(); else if (state !== shown) draw();
  shown = state;
  if (!jobs.some(j => j.state === "waiting" || j.state === "working")) { clearInterval(watching); watching = null; }
}
reload().then(watch);
