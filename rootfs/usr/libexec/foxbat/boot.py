"""Foxbat's start-up menu: which kernels are on the EFI partition, and which one starts.

A kernel is tried once. It becomes the one that starts only when the desktop has come up with it, so one that doesn't work goes away by restarting."""
import contextlib, glob, os, re, subprocess, tempfile

KERNEL = re.compile(r"vmlinuz-([\w.+-]+)")
GRAPHICS = "i915", "amdgpu"


def entry(title, rel, cmdline, ident):
    return f'menuentry "{title}" --id "{ident}" {{\n\tlinux /foxbat/vmlinuz-{rel} {cmdline}\n}}\n'


def menu(releases, cmdline):
    """The whole of grub.cfg. The newest kernel is first."""
    text = f"""# Written by Foxbat. Hold Esc while starting to see this menu.
# cmdline: {cmdline}
set timeout_style=hidden
set timeout=1
set default=0
load_env
if [ -n "${{saved_entry}}" ]; then
	set default="${{saved_entry}}"
fi
if [ -n "${{next_entry}}" ]; then
	set default="${{next_entry}}"
	set next_entry=
	save_env next_entry
fi
"""
    pc = "modprobe.blacklist=" in cmdline
    if pc:
        # Intel's and AMD's drivers are used, unless the first start with them ended without anyone signing in.
        cmdline = re.sub(r"(?<=modprobe\.blacklist=)\S+", lambda m: ",".join(n for n in m[0].split(",") if n not in GRAPHICS), cmdline) + " ${gpu}"
        text += f"""set without="modprobe.blacklist={','.join(GRAPHICS)} foxbat.graphics=off"
if [ "${{graphics}}" = "trying" ]; then
	set graphics=off
	save_env graphics
fi
if [ "${{graphics}}" = "off" ]; then
	set gpu="${{without}}"
elif [ "${{graphics}}" != "on" ]; then
	set graphics=trying
	save_env graphics
fi
"""
    for r in releases:
        text += entry(f"Foxbat, Linux {r}", r, cmdline, r)
    for r in releases[:1]:
        if pc:
            for title, ident, gpu, value in (("without the graphics chip", "nogpu", "${without}", "off"), ("trying the graphics chip again", "gpu", "", "trying")):
                text += entry(f"Foxbat, {title}", r, cmdline, ident).replace("{\n", f'{{\n\tset gpu="{gpu}"\n\tset graphics={value}\n\tsave_env graphics\n', 1)
        text += entry("Foxbat, showing what happens while it starts", r, re.sub(r"loglevel=\d", "loglevel=7", cmdline) + " ignore_loglevel", "verbose")
    return text


def order(r):
    return [int(n) for n in re.findall(r"\d+", r)], r


def read_env(d):
    try:
        with open(d + "/grubenv") as f:
            return dict(line.rstrip("\n").split("=", 1) for line in f if "=" in line and not line.startswith("#"))
    except FileNotFoundError:
        return {}


def write_env(d, env):
    """GRUB wants exactly 1024 bytes, and writes over them in place."""
    text = "# GRUB Environment Block\n" + "".join(f"{k}={v}\n" for k, v in env.items() if v)
    with open(d + "/grubenv", "w") as f:
        f.write(text + "#" * (1024 - len(text)))
        f.flush()
        os.fsync(f.fileno())


def kernels(d):
    return sorted((m[1] for n in os.listdir(d) if (m := KERNEL.fullmatch(n))), key=order, reverse=True)


def write_menu(d, cmdline):
    with open(d + "/grub.cfg.new", "w") as f:
        f.write(menu(kernels(d), cmdline))
        f.flush()
        os.fsync(f.fileno())
    os.replace(d + "/grub.cfg.new", d + "/grub.cfg")


def cmdline(d):
    with open(d + "/grub.cfg") as f:
        m = re.search(r"^# cmdline: (.+)$", f.read(), re.M)
    return m[1] if m else None


def esp():
    """The EFI partition of the disk Foxbat is running from."""
    dev = os.stat("/").st_dev
    part = os.path.realpath(f"/sys/dev/block/{os.major(dev)}:{os.minor(dev)}")
    for p in sorted(glob.glob(os.path.dirname(part) + "/*/partition")):
        with open(os.path.dirname(p) + "/uevent") as f:
            if "PARTNAME=EFI-SYSTEM\n" in f.read():
                return "/dev/" + os.path.basename(os.path.dirname(p))


@contextlib.contextmanager
def folder(write=False):
    """The folder with the kernels, or None if something else starts this computer: a Mac's own menu, or QEMU."""
    dev = None if os.path.exists("/proc/device-tree/chosen/asahi,efi-system-partition") else esp()
    if not dev:
        yield None
        return
    with tempfile.TemporaryDirectory(dir="/run") as at:
        if subprocess.run(["mount", "-t", "vfat", "-o", "rw" if write else "ro", dev, at], capture_output=True).returncode:
            yield None
            return
        try:
            d = at + "/foxbat"
            yield d if os.path.exists(d + "/grub.cfg") and cmdline(d) else None
        finally:
            subprocess.run(["sync"])
            subprocess.run(["umount", at])
