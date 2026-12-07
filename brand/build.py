#!/usr/bin/env python3
"""Build Foxbat branding into out/branding from images/stock-branding."""
import io, json, os, re, shutil, subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import draw, pixel
from pak import Pak

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
STOCK = Path(os.environ.get("FOXBAT_STOCK") or ROOT / "images/stock-branding")    # ChromiumOS's files
OUT = Path(os.environ.get("FOXBAT_OUT") or ROOT / "out/branding")
VERSION = "26.12.0"  # year.month.patch
BG = (0x12, 0x22, 0x3C)  # night-sky boot background
INK = (0xF2, 0xF5, 0xF8)

# Attribution, legal text and credits must keep the upstream names.
KEEP = re.compile(r"copyright|©|Authors|credits|licen[cs]e|terms of service", re.I)
L, R = r"(?<![\w/.\-@#])", r"(?![\w/]|\.(?:com|org)|-\w)"
RULES = [
    (re.compile(L + r"(?:Google )?Chrom(?:e|ium) ?OS(?: Flex)?" + R), "Foxbat"),
    (re.compile(L + r"Chrome devices" + R), "Foxbat devices"),
    (re.compile(L + r"Chrome device" + R), "Foxbat device"),
    (re.compile(L + r"Chromebooks" + R), "Foxbat devices"),
    (re.compile(L + r"Chromebook" + R), "Foxbat device"),
    (re.compile(L + r"Chrome(?:base|bit|box)es" + R), "Foxbat devices"),
    (re.compile(L + r"Chrome(?:base|bit|box)" + R), "Foxbat device"),
]


def rebrand(text):
    for rx, new in RULES:
        text = rx.sub(new, text)
    return text


def svg(name, w):
    p = subprocess.run(["rsvg-convert", "-w", str(w), str(HERE / name)], capture_output=True, check=True)
    return Image.open(io.BytesIO(p.stdout)).convert("RGBA")


def png(im):
    b = io.BytesIO()
    im.save(b, "PNG", optimize=True)
    return b.getvalue()


def dest(rel):
    p = OUT / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    return p


def locales():
    d = "opt/google/chrome/locales"
    total = 0
    for src in sorted((STOCK / d).glob("*.pak")):
        if src.stat().st_size < 1000:
            continue
        pak, n = Pak(src), 0
        enc = "utf-16-le" if pak.enc & 0xFF == 2 else "utf-8"
        for rid in pak.ids:
            try:
                old = pak.data[rid].decode(enc)
            except UnicodeDecodeError:  # binary resource
                continue
            if KEEP.search(old):
                continue
            # en-US greeting, matched by text so it survives new resource ids
            if src.name == "en-US.pak" and old == "Welcome to your $1":
                new = "Welcome to Foxbat"
            elif src.name == "en-US.pak" and old == "Fast. Secure. Effortless.":
                new = "Easy on top. Gentoo underneath."
            elif src.name == "en-US.pak" and "changed your Google Account password recently" in old:
                new = "Foxbat can't recover a forgotten password. To start fresh, choose Add Person."
            elif "open source" in old and "made possible" in old:
                new = old.replace("ChromiumOS is", "Foxbat is based on ChromiumOS and is")
            else:
                new = rebrand(old)
            if new != old:
                pak.put(rid, new.encode(enc))
                n += 1
        if n:
            pak.save(dest(f"{d}/{src.name}"))
            total += n
    print("strings changed:", total)


def packs():
    # The browser is still Chromium, so it keeps Chromium's logo.
    for name in ("chrome_100_percent.pak", "chrome_200_percent.pak", "resources.pak"):
        pak = Pak(STOCK / "opt/google/chrome" / name)
        if name == "resources.pak":
            local_accounts(pak)
            settings(pak)
        pak.save(dest(f"opt/google/chrome/{name}"))


UNPACKED = {}


def find(pak, *needles):
    """Find the one OOBE resource containing all needles, so ids can change between releases."""
    hits = []
    for rid in pak.ids:
        body = pak.data[rid]
        if body[:4] == b"\x28\xb5\x2f\xfd":
            key = id(body), len(body)
            if key not in UNPACKED:
                UNPACKED[key] = pak.get(rid)[0], body        # keep body, so that its id isn't used again
            body = UNPACKED[key][0]
        if all(n in body for n in needles):
            hits.append(rid)
    if len(hits) != 1:
        raise SystemExit(f"expected one resource with {needles}, found {hits}")
    return hits[0]


def local_accounts(pak):
    """Replace ChromeOS's Google account page with a local Foxbat account page."""
    rid = find(pak, b'id="userCreationDialog"', b"getTemplate")
    old, comp = pak.get(rid)
    old = old.decode()
    html = (HERE / "oobe/user_creation.html").read_text()
    a, b = old.index("<style"), old.index("<!--_html_template_end_-->")
    pak.put(rid, (old[:a] + html + old[b:]).encode(), comp)

    rid = find(pak, b'"user-creation-element"', b"customElements.define(UserCreation.is")
    old, comp = pak.get(rid)
    old = old.decode()
    js = (HERE / "oobe/user_creation_class.js").read_text()
    imp = 'import"//resources/ash/common/cr_elements/cr_input/cr_input.js";'
    old = old.replace("import", imp + "import", 1)
    pak.put(rid, (old[:old.index("export class UserCreation ")] + js).encode(), comp)

    # Foxbat does not use Google API keys, so do not warn about them.
    rid = find(pak, b"class ApiKeysNoticeElement")
    old, comp = pak.get(rid)
    new = old.replace(b"if(!loadTimeData.valueExists(missingApiId)){return}", b"return;")
    assert new != old
    pak.put(rid, new, comp)
    # Foxbat is always in what ChromeOS calls developer mode. Don't offer its remote-control features at setup.
    rid = find(pak, b'initializeLoginScreen("WelcomeScreen")')
    old, comp = pak.get(rid)
    new, n = re.subn(rb'this\.debuggingLinkVisible=data&&"isDeveloperMode"in data&&data\["isDeveloperMode"\]', b"this.debuggingLinkVisible=false", old)
    assert n == 1, n
    pak.put(rid, new, comp)
    # Account recovery needs Google's servers; move past that page if it cannot be set up.
    rid = find(pak, b"class CryptohomeRecoverySetup", b"onSetupFailed(){")
    old, comp = pak.get(rid)
    new, n = re.subn(rb"onSetupFailed\(\)\{[^{}]*\}", b'onSetupFailed(){this.userActed("skip")}', old)
    assert n == 1, n
    pak.put(rid, new, comp)
    print("local account page installed")


def settings(pak):
    """Leave out the page for Android phones, which need a Google account."""
    rid = find(pak, b'"os-settings-menu"', b"multidevicePageTitle")
    old, comp = pak.get(rid)
    new, n = re.subn(rb'\{section:Section\.kMultiDevice,path:`[^`]*`,icon:"os-settings:connected-devices",label:[^{}]*?,sublabel:this\.multideviceMenuItemDescription_\},?', b"", old)
    assert n == 1, n
    pak.put(rid, new, comp)


def splash():
    a = "usr/share/chromeos-assets"
    font = str(next(STOCK.glob("NotoSans-Bold.ttf"), None) or next((STOCK / "usr/share/fonts").rglob("NotoSans-Bold.ttf")))  # open font from ChromiumOS
    frames = sorted((STOCK / a / "images_100_percent").glob("boot_splash_frame*.png"))
    for scale, sub in ((1, "images_100_percent"), (2, "images_200_percent")):
        w, h, s = 360 * scale, 260 * scale, 170 * scale
        f = ImageFont.truetype(font, 46 * scale)
        jet = svg("mark.svg", s)
        last = len(frames) - 1
        for k, frame in enumerate(frames):
            im = Image.new("RGBA", (w, h), BG + (255,))
            u = min(k / (last - 3), 1)
            y = int((1 - u) ** 3 * (h - 10 * scale)) + 4 * scale  # climbs in from below and settles
            layer = Image.new("RGBA", (w, h))
            layer.paste(jet, ((w - s) // 2, y))
            im.alpha_composite(layer)
            t = min(max((k - last + 4) / 4, 0), 1)
            txt = Image.new("RGBA", (w, h))
            ImageDraw.Draw(txt).text((w // 2, 226 * scale), "Foxbat", font=f, fill=INK + (int(255 * t),), anchor="mm")
            im.alpha_composite(txt)
            im.convert("RGB").save(dest(f"{a}/{sub}/{frame.name}"))
    dest(f"{a}/splash_background").write_text("0x%02x%02x%02x%02x\n" % ((0xFF,) + BG))


def wallpaper():
    shelf = "usr/share/foxbat/wallpapers"
    for name, about in pixel.SCENES.items():
        pixel.scene(name).resize((2560, 1600), Image.NEAREST).save(dest(f"{shelf}/Pixel art/{about['title']}.png"), optimize=True)
    svg("wallpaper.svg", 2560).convert("RGB").save(dest(f"{shelf}/Classic/Interceptor.jpg"), quality=92)
    a = "usr/share/chromeos-assets/wallpaper"
    for size, w, h in (("large", 2560, 1600), ("small", 1280, 800)):
        im = pixel.scene("dusk").resize((w, h), Image.NEAREST)
        for kind in ("default", "guest", "child"):
            im.save(dest(f"{a}/{kind}_{size}.jpg"), quality=95, subsampling=0)


def fastfetch():
    """Fastfetch's own settings, with Foxbat's logo: fastfetch doesn't know Foxbat yet."""
    dest("usr/share/foxbat/logo.txt").write_text(pixel.terminal())
    # Its usual list, which a settings file has to repeat. The account's name isn't the one fastfetch would find, and only one disk is of interest.
    modules = [{"type": "command", "key": " ", "keyColor": "38;2;255;138;61", "text": "echo ${FOXBAT_USER:-$USER}@$(hostname)"}]
    modules += "separator os host kernel uptime packages shell display de wm wmtheme theme icons font cursor terminal terminalfont cpu gpu memory swap".split()
    modules += [{"type": "disk", "folders": "/"}, "localip", "battery", "poweradapter", "locale", "break", "colors"]
    dest("etc/xdg/fastfetch/config.jsonc").write_text(json.dumps({
        "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
        "logo": {"type": "file", "source": "/usr/share/foxbat/logo.txt", "color": {"1": "38;2;255;138;61", "2": "38;2;226;87;28"}},
        "display": {"color": {"keys": "38;2;255;138;61", "title": "38;2;255;138;61"}}, "modules": modules}, indent=2) + "\n")
    for place in ("usr/share/pixmaps/foxbat.svg", "usr/share/icons/hicolor/scalable/apps/foxbat.svg"):
        shutil.copy(HERE / "mark.svg", dest(place))


def system():
    lsb = (STOCK / "etc/lsb-release").read_text()
    # Leave CHROMEOS_RELEASE_NAME alone: Chrome crashes at startup unless it is "Chromium OS".
    lsb = re.sub(r"(?m)^(CHROMEOS_RELEASE_DESCRIPTION)=(\S+).*", rf"\1=Foxbat {VERSION} (ChromiumOS \2)", lsb)
    dest("etc/lsb-release").write_text(lsb)
    flags = (STOCK / "etc/chrome_dev.conf").read_text() + (HERE / "chrome_flags.conf").read_text()
    dest("etc/chrome_dev.conf").write_text(flags)
    build = re.search(r"BUILD_ID=(\S+)", (STOCK / "etc/os-release").read_text())[1]
    dest("etc/os-release").write_text(
        f'NAME=Foxbat\nPRETTY_NAME="Foxbat {VERSION}"\nID=foxbat\nID_LIKE="chromiumos gentoo"\n'
        f"VERSION={VERSION}\nVERSION_ID={VERSION}\nBUILD_ID={build}\nLOGO=foxbat\nANSI_COLOR=\"38;2;255;138;61\"\n"
        "HOME_URL=https://github.com/poopware-laboratories/foxbat\nBUG_REPORT_URL=https://github.com/poopware-laboratories/foxbat/issues\n")
    issue = (STOCK / "etc/issue").read_text()
    dest("etc/issue").write_text(f"Foxbat {VERSION} - easy on top, Gentoo underneath\n\n" + issue)


if __name__ == "__main__":
    if OUT.exists() and "FOXBAT_OUT" not in os.environ:
        shutil.rmtree(OUT)
    for step in (locales, packs, splash, wallpaper, fastfetch, system):
        step()
