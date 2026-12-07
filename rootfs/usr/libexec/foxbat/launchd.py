#!/usr/bin/env python3
"""Shows Portage-installed Linux apps in the ChromiumOS launcher.

`generate` writes a preinstalled-web-app description for every desktop file. Chrome turns
those into launcher icons. `serve` listens on localhost and starts the app when its icon is
clicked. The address contains a secret, so ordinary web pages cannot start programs.
"""
import configparser, fcntl, glob, hashlib, html, json, os, re, secrets, shlex, shutil, subprocess, sys, tempfile, threading, time, zlib, struct
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = 7025
APPS = "/usr/foxbat/apps"
SECRET = "/usr/foxbat/launch-secret"
TLS = "/usr/foxbat/wallpaper-tls"
AT_START = "/run/foxbat-apps.json"     # the apps there were when the desktop started
WALLPAPERS = "/usr/share/foxbat/wallpapers"
SKIP = re.compile(r"^(foot|foot-server|footclient|xfce4-about|org\.xfce\.mousepad-settings|org\.freedesktop\.Xwayland|bssh|bvnc|avahi-discover|cups|Waydroid|waydroid\..*)$")

# Apps that are web pages: where they are on Hangar's server.
PAGES = {"foxbat-hangar": "", "foxbat-maintenance": "maintenance/"}

# Settings that take away what needs a Google account and an Android phone.
NO_PHONE = {"phone_hub": {"allowed": False}, "phone_hub_notifications": {"allowed": False}, "phone_hub_camera_roll": {"allowed": False},
            "phone_hub_task_continuation": {"allowed": False}, "easy_unlock": {"allowed": False}, "tether": {"allowed": False},
            "wifi_sync": {"allowed": False}, "eche": {"allowed": False}, "multidevice": {"sms_connect_allowed": False}, "nearby_sharing": {"allowed": False, "enabled": False}}

# The launcher would find the whole computer's files, through My files. The Files app can still search them.
SEARCH = {"file_search_enabled": False, "help_search_enabled": False, "play_store_search_enabled": False}


def secret():
    return open(SECRET).read().strip()


def desktop_files():
    seen = {}
    for d in ("/usr/local/share/applications", "/usr/share/applications", "/var/lib/flatpak/exports/share/applications"):
        for f in sorted(glob.glob(d + "/*.desktop")):
            name = os.path.basename(f)[:-8]
            if name in seen or SKIP.match(name):
                continue
            c = configparser.RawConfigParser(strict=False, interpolation=None)
            c.optionxform = str
            try:
                c.read(f, encoding="utf-8")
                e = c["Desktop Entry"]
            except (configparser.Error, KeyError, UnicodeDecodeError):
                continue
            if e.get("Type") != "Application" or e.get("NoDisplay", "").lower() == "true" or e.get("Hidden", "").lower() == "true" or "Exec" not in e:
                continue
            if e.get("TryExec") and not shutil.which(e["TryExec"]):
                continue
            seen[name] = e
    return seen


def app_url(name):
    if name in PAGES:
        try:
            return f"http://127.0.0.1:7027/{open('/usr/foxbat/hangar-secret').read().strip()}/{PAGES[name]}"
        except OSError:
            pass
    return f"http://127.0.0.1:{PORT}/{secret()}/{name}/"


def app_id(name):
    """Chrome names a web app after a hash of a hash of its address, spelled with a to p."""
    digest = hashlib.sha256(hashlib.sha256(app_url(name).encode()).digest()).hexdigest()
    return "".join(chr(ord("a") + int(c, 16)) for c in digest[:32])


WINDOWS = {"foxbat-android": "Waydroid", "gimp": "org.gimp.GIMP"}    # windows not named after their desktop file


def registry():
    """The list in which Chrome looks up which app a Linux window belongs to."""
    out = {}
    for name, e in desktop_files().items():
        if e.get("X-Foxbat-Page"):
            continue
        window = WINDOWS.get(name, name)
        out[app_id(name)] = {
            "desktop_file_id": window, "startup_wm_class": e.get("StartupWMClass", window), "name": {"": e["Name"]},
            "vm_type": 99,   # none Chrome knows, or it would start the app in a virtual machine
            "vm_name": "foxbat", "container_name": "foxbat", "startup_notify": False, "no_display": False}
    return out


def command(name, e, env):
    argv = [a for a in shlex.split(e["Exec"]) if not re.fullmatch(r"%[fFuUdDnNickvm]|@@u?", a)]
    if e.get("Terminal", "").lower() != "true":
        return argv
    if not shutil.which("poopterm"):
        return ["foot", "-W", "100x30", "-a", name, "-T", e["Name"], "-e"] + argv
    fd, env["FOXBAT_RUN"] = tempfile.mkstemp(prefix="run-", dir="/run/foxbat")
    with open(fd, "w") as f:
        f.write("".join(a + "\0" for a in argv))
    env["FOXBAT_TITLE"] = e["Name"]
    env["SHELL"] = "/usr/libexec/foxbat/terminal-program"
    return ["poopterm", "--app-id", name]


def png(path, rgb, size=128):
    """A plain rounded square, for apps without a usable icon."""
    r = size // 5
    rows = b""
    for y in range(size):
        row = b"\0"
        for x in range(size):
            dx, dy = max(r - x, x - (size - 1 - r), 0), max(r - y, y - (size - 1 - r), 0)
            inside = dx * dx + dy * dy <= r * r
            row += bytes(rgb) + (b"\xff" if inside else b"\0")
        rows += row
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def icon_files(e):
    name = e.get("Icon", "")
    found = [name] if name.startswith("/") and os.path.exists(name) else []
    if name and not found:
        for base in ("/usr/share/icons/hicolor", "/var/lib/flatpak/exports/share/icons/hicolor", "/usr/share/icons/Adwaita", "/usr/share/icons/breeze"):
            found += glob.glob(f"{base}/*/*/{glob.escape(name)}.png") + glob.glob(f"{base}/*/*/{glob.escape(name)}.svg")
        found += [p for p in (f"/usr/share/pixmaps/{name}.png", f"/usr/share/pixmaps/{name}.svg", f"/usr/share/pixmaps/{name}") if os.path.isfile(p)]
    return found


def icon(e, out):
    found = icon_files(e)
    def rank(p):
        if p.endswith(".svg"):
            return 1000 if shutil.which("rsvg-convert") else -1
        m = re.search(r"/(\d+)x\d+", p)
        return int(m[1]) if m else 48
    for p in sorted(found, key=rank, reverse=True):
        if p.endswith(".svg"):
            if shutil.which("rsvg-convert") and subprocess.run(["rsvg-convert", "-w", "192", "-h", "192", "-a", p, "-o", out]).returncode == 0:
                return
        elif p.endswith(".png"):
            shutil.copyfile(p, out)
            return
    h = hashlib.sha1(e["Name"].encode()).digest()
    png(out, [60 + b % 120 for b in h[:3]])


def generate():
    lock = open("/run/foxbat-apps.lock", "w")      # Hangar and the watcher both do this
    fcntl.flock(lock, fcntl.LOCK_EX)
    os.makedirs(os.path.dirname(SECRET), exist_ok=True)
    if not os.path.exists(SECRET):
        fd = os.open(SECRET, os.O_WRONLY | os.O_CREAT, 0o640)
        os.write(fd, secrets.token_urlsafe(24).encode())
        os.close(fd)
    shutil.chown(SECRET, "root", "chronos")
    tmp = APPS + ".new"
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    for name, e in desktop_files().items():
        url = app_url(name)
        icon(e, f"{tmp}/{name}.png")
        json.dump({"app_url": url, "launch_container": "window", "user_type": ["unmanaged", "managed", "child"],
                   "only_use_offline_manifest": True,
                   "offline_manifest": {"name": e["Name"], "start_url": url, "scope": url, "display": "standalone" if name in PAGES else "minimal-ui",
                                        "icon_any_pngs": [name + ".png"], "theme_color_argb_hex": "FF12223C"}},
                  open(f"{tmp}/{name}.json", "w"), indent=1)
    subprocess.run(["chown", "-R", "root:chronos", tmp])
    subprocess.run(["chmod", "-R", "u=rwX,g=rX,o=", tmp])
    shutil.rmtree(APPS, ignore_errors=True)
    os.rename(tmp, APPS)
    announce()


def announce():
    """Chrome reads its list of apps when someone signs in. Have it add the ones installed since then."""
    names = [n for n in desktop_files() if n not in PAGES]
    if not os.path.exists(AT_START):
        with open(AT_START, "w") as f:
            json.dump(names, f)
        return
    with open(AT_START) as f:
        known = json.load(f)
    new = [n for n in names if n not in known]
    if not new or not glob.glob("/home/chronos/u-*/Preferences"):      # nobody is signed in
        return
    import chrome
    for n in new:
        chrome.add_app(app_url(n), desktop_files()[n]["Name"])
        known.append(n)
        with open(AT_START, "w") as f:
            json.dump(known, f)


def watch():
    """Notice apps that come and go, however they were installed."""
    dirs = ("/usr/local/share/applications", "/usr/share/applications", "/var/lib/flatpak/exports/share/applications")
    stamp = lambda: [os.stat(d).st_mtime_ns if os.path.isdir(d) else 0 for d in dirs]
    was = stamp()
    while True:
        time.sleep(2)
        now = stamp()
        if now != was:
            # Let the installation finish: an app's icon can arrive long after the app.
            for _ in range(20):
                time.sleep(3)
                if stamp() == now and not [e for e in desktop_files().values() if e.get("Icon") and not icon_files(e)]:
                    break
                now = stamp()
            was = now
            try:
                generate()
            except Exception as err:     # the next change gets another try
                print(err, flush=True)


def field(n, value):
    """One protocol-buffer field: a number, or text or another message."""
    def varint(v):
        out = b""
        while v > 127:
            out, v = out + bytes([v & 127 | 128]), v >> 7
        return out + bytes([v])
    if isinstance(value, int):
        return varint(n << 3) + varint(value)
    value = value.encode() if isinstance(value, str) else value
    return varint(n << 3 | 2) + varint(len(value)) + value


def wallpapers():
    """{collection: [file, ...]} from /usr/share/foxbat/wallpapers/<Collection>/<Name>.<type>"""
    out = {}
    for f in sorted(glob.glob(WALLPAPERS + "/*/*"), reverse=True):
        if f.endswith((".png", ".jpg")):
            out.setdefault(os.path.basename(os.path.dirname(f)), []).append(f)
    return out


def wallpaper_proto(f):
    """An image in the form Chrome expects from Google's wallpaper service."""
    n = zlib.crc32(f.encode())
    url = f"https://127.0.0.1:{PORT + 1}/wallpaper/image/{n}"   # Chrome shows no http images here
    name = os.path.splitext(os.path.basename(f))[0]
    fixed64 = lambda i, v: bytes([i << 3 | 1]) + struct.pack("<Q", v)
    return fixed64(1, n) + field(2, url) + field(4, field(1, name)) + field(4, field(1, "Foxbat")) + fixed64(6, n)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, body, kind):
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        """Chrome's wallpaper picker; wallpaper-source sends it here instead of to Google."""
        size = int(self.headers.get("Content-Length") or 0)
        asked = self.rfile.read(min(size, 65536))
        if self.path.startswith("/wallpaper/collections"):
            out = b"".join(field(1, field(1, name) + field(2, name) + b"".join(field(3, wallpaper_proto(f)) for f in files))
                           for name, files in wallpapers().items())
        elif self.path.startswith("/wallpaper/collection-images"):
            out = b"".join(field(1, wallpaper_proto(f)) for name, files in wallpapers().items() if field(1, name) in asked for f in files)
        elif self.path.startswith("/wallpaper/image?"):          # "Change daily"
            files = [f for name, files in wallpapers().items() if field(1, name) in asked for f in files]
            if not files:
                return self.send_error(404)
            out = field(1, wallpaper_proto(secrets.choice(files)))
        else:
            return self.send_error(404)
        self.reply(out, "application/x-protobuf")

    def do_GET(self):
        wanted = re.match(r"/wallpaper/image/(\d+)", self.path)
        if wanted:
            for f in sum(wallpapers().values(), []):
                if zlib.crc32(f.encode()) == int(wanted[1]):
                    with open(f, "rb") as img:
                        return self.reply(img.read(), "image/png" if f.endswith(".png") else "image/jpeg")
            return self.send_error(404)
        parts = self.path.split("?")[0].strip("/").split("/")
        apps = desktop_files()
        if len(parts) == 3 and secrets.compare_digest(parts[0].encode(), secret().encode()) and parts[1] in apps:
            if parts[2] == "icon.png":
                with open(f"{APPS}/{parts[1]}.png", "rb") as f:
                    return self.reply(f.read(), "image/png")
        # Only a real navigation may start a program, never a page's image, script or fetch.
        mine = len(parts) == 2 and secrets.compare_digest(parts[0].encode(), secret().encode()) \
            and self.headers.get("Host") == f"127.0.0.1:{PORT}" and self.headers.get("Sec-Fetch-Dest") == "document"
        if not mine:
            return self.send_error(404)
        if parts[1] not in apps:
            return self.reply(b"<!doctype html><meta charset=utf-8><meta name=color-scheme content='light dark'><title>Not installed</title><body style='font:16px sans-serif;padding:2em'>"
                              b"<h2>This app isn\xe2\x80\x99t installed any more</h2><p>To remove its icon, right-click it and choose Uninstall.", "text/html")
        e = apps[parts[1]]
        if self.headers.get("X-Foxbat-Add"):     # it's being added to the launcher, not started
            return self.reply(f"<!doctype html><title>{html.escape(e['Name'])}</title><link rel=icon type=image/png sizes=192x192 href=icon.png>".encode(), "text/html; charset=utf-8")
        env = {k: v for k, v in os.environ.items() if k not in ("LD_LIBRARY_PATH",)}
        try:
            p = subprocess.Popen(command(parts[1], e, env), env=env, start_new_session=True, stdin=subprocess.DEVNULL, cwd=os.environ.get("HOME", "/"))
            threading.Thread(target=p.wait, daemon=True).start()     # not SIGCHLD ignored: apps would inherit that, and break
            body = "<script>close()</script>"
        except OSError as err:
            body = f"Foxbat couldn't start {html.escape(e['Name'])}: {html.escape(str(err))}"
        body = f"<!doctype html><meta name=color-scheme content='light dark'><title>{html.escape(e['Name'])}</title>{body}".encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    if sys.argv[1:] == ["generate"]:
        generate()
    elif sys.argv[1:] == ["watch"]:
        watch()
    else:
        if os.path.exists(TLS + ".key"):
            import ssl
            tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            tls.load_cert_chain(TLS + ".crt", TLS + ".key")
            images = ThreadingHTTPServer(("127.0.0.1", PORT + 1), Handler)
            images.socket = tls.wrap_socket(images.socket, server_side=True, do_handshake_on_connect=False)
            threading.Thread(target=images.serve_forever, daemon=True).start()
        ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
