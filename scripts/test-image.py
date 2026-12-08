#!/usr/bin/python3
"""Tests a Foxbat ISO without a person: installs it in QEMU, starts what it installed, and waits for the sign-in screen.

  test-image.py FOXBAT.iso OUT-DIR

OUT-DIR gets the serial logs, pictures of the screen, and what was running when it finished.
It works with ISOs made before it: it types into the installer's own debugging shell (foxbat.debug).
Uses KVM when it can, otherwise QEMU emulates, which is much slower. Exits 0 when the sign-in screen showed.
  TIMEOUT=minutes      how long to wait for the sign-in screen (default: 20 with KVM, 120 without)
  KEEP_DISK=path       keep the installed disk there"""
import base64, json, os, platform, re, shutil, socket, subprocess, sys, tempfile, time

SHOWN = "FOXBAT-TEST: the sign-in screen is showing"


def say(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


class VM:
    """A QEMU with its serial port and QMP on Unix sockets, and everything the serial port says copied to a log."""

    def __init__(self, arch, args, log, run):
        self.run, self.log, self.seen = run, open(log, "w", errors="replace"), ""
        ser, qmp = f"{run}/serial.sock", f"{run}/qmp.sock"
        for s in (ser, qmp):
            if os.path.exists(s):
                os.remove(s)
        self.p = subprocess.Popen([f"qemu-system-{arch}", *args, "-display", "none", "-chardev", f"socket,id=ser,path={ser},server=on,wait=off",
                                   "-serial", "chardev:ser", "-qmp", f"unix:{qmp},server=on,wait=off"], stdin=subprocess.DEVNULL)
        self.ser = self._connect(ser)
        self.ser.setblocking(False)
        self.qmp = self._connect(qmp)
        self.qmp.settimeout(30)
        self.qfile = self.qmp.makefile("rw")
        self.qfile.readline()
        self.command("qmp_capabilities")

    def _connect(self, path):
        for _ in range(100):
            if self.p.poll() is not None:
                sys.exit(f"QEMU stopped ({self.p.returncode})")
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(path)
                return s
            except OSError:
                time.sleep(.2)
        sys.exit("QEMU didn't start")

    def command(self, name, **args):
        self.qfile.write(json.dumps({"execute": name, "arguments": args}) + "\n")
        self.qfile.flush()
        while True:
            r = json.loads(self.qfile.readline())
            if "return" in r or "error" in r:
                return r

    def picture(self, path):
        # A key wakes the screen, which ChromiumOS turns off after a few minutes. Shift does nothing on the sign-in screen.
        self.command("send-key", keys=[{"type": "qcode", "data": "shift"}])
        time.sleep(1)
        r = self.command("screendump", filename=path, format="png")
        if "error" in r:
            say("no picture:", r["error"].get("desc"))

    def read(self):
        try:
            data = self.ser.recv(65536)
        except BlockingIOError:
            return ""
        text = data.decode(errors="replace")
        self.log.write(text)
        self.log.flush()
        self.seen = (self.seen + text)[-200000:]
        return text

    def wait(self, pattern, minutes, every=None):
        """Until the serial port says pattern (a regular expression). every: (seconds, function) to call meanwhile."""
        end, nxt = time.time() + minutes * 60, time.time()
        while time.time() < end:
            if self.p.poll() is not None:
                return None
            self.read()
            m = re.search(pattern, self.seen, re.S)
            if m:
                self.seen = self.seen[m.end():]
                return m
            if every and time.time() >= nxt:
                every[1]()
                nxt = time.time() + every[0]
            time.sleep(.5)
        return None

    def type(self, line):
        self.ser.setblocking(True)
        self.ser.sendall(line.encode() + b"\n")
        self.ser.setblocking(False)

    def shell(self, minutes=10):
        """Waits for the shell on the serial port to answer."""
        end = time.time() + minutes * 60
        while time.time() < end:
            self.type("echo FOXBAT-TEST-$((40+2))")
            if self.wait(r"FOXBAT-TEST-42", .3):
                return True
            if self.p.poll() is not None:
                return False
        return False

    def do(self, command, minutes):
        """Runs a command in that shell, and gives its exit status, or None if it didn't finish."""
        self.type(f"{command}; echo FOXBAT-TEST-DONE-$((0+$?))")
        m = self.wait(r"FOXBAT-TEST-DONE-(\d+)", minutes)
        return int(m[1]) if m else None

    def stop(self, minutes=3):
        try:
            self.command("system_powerdown")
            self.p.wait(minutes * 60)
        except Exception:
            pass
        if self.p.poll() is None:
            self.p.kill()
            self.p.wait()
        self.read()
        self.log.close()


def extract(iso, path, out):
    subprocess.run(["xorriso", "-osirrox", "on", "-indev", iso, "-extract", path, out], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def firmware(arch, run):
    """The UEFI firmware, and a copy of its settings to write to."""
    for code, vars in {"x86_64": [("/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd"), ("/usr/share/OVMF/OVMF_CODE.fd", "/usr/share/OVMF/OVMF_VARS.fd")],
                       "aarch64": [("/usr/share/AAVMF/AAVMF_CODE.fd", "/usr/share/AAVMF/AAVMF_VARS.fd")]}[arch]:
        if os.path.exists(code):
            shutil.copyfile(vars, f"{run}/vars.fd")
            return ["-drive", f"if=pflash,format=raw,readonly=on,file={code}", "-drive", f"if=pflash,format=raw,file={run}/vars.fd"]
    sys.exit("no UEFI firmware for " + arch)


# Put on the installed disk, for the test only: a shell on the serial port, and a line there when the sign-in screen shows.
TEST_JOBS = {
    "foxbat-test-shell.conf": """description "Foxbat's test: a shell on the serial port"
start on startup
respawn
script
  tty=/dev/ttyS0; [ -e /dev/ttyAMA0 ] && tty=/dev/ttyAMA0
  # -w: without it, setsid starts bash apart and leaves, Upstart starts another, and several read the port at once
  exec setsid -w -c /bin/bash -i <$tty >$tty 2>&1
end script
""",
    "foxbat-test-shown.conf": f"""description "Foxbat's test: says when the sign-in screen shows"
start on login-prompt-visible
task
exec sh -c 'echo "<3>{SHOWN}" > /dev/kmsg'
""",
}

# What's worth knowing about the installed system at the end, whether it worked or not.
LOOK = [
    "uptime", "command -v foxbat-info >/dev/null && foxbat-info", "initctl status ui", "initctl list | grep -v 'start/running' | sort", "ls -la /var/spool/crash /home/chronos/crash 2>/dev/null",
    "tail -n 60 /var/log/ui/ui.LATEST", "tail -n 80 /var/log/chrome/chrome", "grep -iE 'respawn|terminated|killed' /var/log/messages | tail -n 40",
    "dmesg | grep -iE 'segfault|oops|bug:|error|fail|coredump' | tail -n 60", "ps -eo pid,etime,rss,args --sort=-rss | head -n 25 | cut -c 1-160", "df -h / /mnt/stateful_partition",
]


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    iso, out = os.path.realpath(sys.argv[1]), os.path.realpath(sys.argv[2])
    os.makedirs(out, exist_ok=True)
    run = tempfile.mkdtemp(prefix="foxbat-test-")
    arch = "x86_64" if "x86_64" in os.path.basename(iso) else "aarch64"
    kvm = platform.machine() == arch and os.access("/dev/kvm", os.W_OK)
    say(f"{arch}, {'with KVM' if kvm else 'emulated, which is slow'}")
    machine = ["-machine", "q35" if arch == "x86_64" else "virt", "-accel", "kvm" if kvm else "tcg", "-cpu", "host" if kvm else "max",
               "-smp", os.environ.get("CPUS", str(min(4, os.cpu_count() or 1))), "-m", os.environ.get("MEM", "6144"),
               "-device", "qemu-xhci", "-device", "usb-kbd", "-device", "usb-tablet", "-device", "virtio-rng-pci",
               "-device", "virtio-gpu-pci,xres=1280,yres=800", "-netdev", "user,id=n", "-device", "virtio-net-pci,netdev=n"]
    if arch == "x86_64":
        machine += ["-vga", "none"]
    serial = "ttyS0" if arch == "x86_64" else "ttyAMA0"
    disk = os.environ.get("KEEP_DISK") or f"{run}/disk.qcow2"
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", disk, "40G"], check=True)

    say("== installing")
    for f in ("vmlinuz", "initrd", "grub.cfg"):
        extract(iso, f"/foxbat/{f}", f"{run}/{f}")
    # The first entry of the ISO's menu, as it would start, with the installer's shell on the serial port.
    args = re.search(r"linux /foxbat/vmlinuz (.*)", open(f"{run}/grub.cfg").read())[1]
    args = re.sub(r"\b(quiet|loglevel=\d)\b", "", args) + f" loglevel=4 console={serial},115200 foxbat.debug"
    vm = VM(arch, machine + ["-kernel", f"{run}/vmlinuz", "-initrd", f"{run}/initrd", "-append", args,
                             "-drive", f"if=none,id=iso,format=raw,readonly=on,file={iso}", "-device", "virtio-blk-pci,drive=iso",
                             "-drive", f"if=none,id=d,format=qcow2,discard=unmap,file={disk}", "-device", "virtio-blk-pci,drive=d"], f"{out}/install-serial.log", run)
    started = time.time()

    def picture(name=None):
        vm.picture(f"{out}/{name or 'screen-%03dmin' % ((time.time() - started) / 60)}.png")

    ok = vm.shell(30 if kvm else 90)
    if ok:
        picture("installer")
        status = vm.do("/usr/libexec/foxbat/installer/install --disk /dev/vdb --apps ready", 30 if kvm else 180)
        say("installer finished:", status)
        ok = status == 0
    if ok:
        # The test's own jobs; and on PCs, the installed system's messages on the serial port too (Arm Foxbats always have them).
        jobs = "".join(f"echo {base64.b64encode(text.encode()).decode()} | base64 -d > /mnt/target/etc/init/{name} && " for name, text in TEST_JOBS.items())
        # ChromiumOS's own login prompt on the serial port, on ARM, would read half of what the test types.
        getty = "for f in $(grep -lE 'agetty|getty' /mnt/target/etc/init/*.conf); do echo manual > ${f%.conf}.override; echo \"no $f\"; done; "
        ok = vm.do("mkdir -p /mnt/target /mnt/efi && mount /dev/vdb3 /mnt/target && mount /dev/vdb12 /mnt/efi && " + jobs + getty +
                   ("sed -i 's/console=tty1 /console=tty1 console=ttyS0,115200 /' /mnt/efi/foxbat/grub.cfg && " if arch == "x86_64" else "") + "cat /mnt/efi/foxbat/grub.cfg && "
                   "umount /mnt/target /mnt/efi && sync", 5) == 0
    vm.type("echo o > /proc/sysrq-trigger")        # the installer doesn't answer the power button
    vm.stop()
    if not ok:
        say("FAILED: the install didn't finish. See install-serial.log")
        return 1

    say("== starting what it installed")
    vm = VM(arch, machine + firmware(arch, run) + ["-drive", f"if=none,id=d,format=qcow2,discard=unmap,file={disk}", "-device", "virtio-blk-pci,drive=d,bootindex=0"],
            f"{out}/serial.log", run)
    started = time.time()
    minutes = float(os.environ.get("TIMEOUT") or (20 if kvm else 120))
    shown = vm.wait(re.escape(SHOWN), minutes, every=(60, picture))
    took = (time.time() - started) / 60
    if shown:
        say(f"the sign-in screen showed after {took:.1f} minutes")
        vm.wait(r"$^", .5 if kvm else 5)          # for it to finish drawing, which takes minutes when emulated
    else:
        say(f"FAILED: no sign-in screen after {took:.1f} minutes")
    picture("last")
    with open(f"{out}/looked.txt", "w") as f:
        if vm.shell(3):
            vm.do("dmesg -n 1", 1)          # the kernel's messages would get mixed in with the answers
            for c in LOOK:
                vm.seen = ""
                vm.type(f"echo FOXBAT-TEST-BEGIN; ({c}) 2>&1 | cat; echo FOXBAT-TEST-END")
                m = vm.wait(r"FOXBAT-TEST-BEGIN\r?\n(.*?)FOXBAT-TEST-END", 2)
                f.write(f"== {c}\n{m[1] if m else '(no answer)'}\n")
        else:
            f.write("The serial port's shell didn't answer.\n")
    vm.stop()
    with open(f"{out}/result.txt", "w") as f:
        f.write(f"{'passed' if shown else 'failed'}: {arch}, {'KVM' if kvm else 'emulated'}, {took:.1f} minutes\n")
    shutil.rmtree(run, ignore_errors=True)
    return 0 if shown else 1


if __name__ == "__main__":
    sys.exit(main())
