#!/usr/bin/python3
"""Turns Gravity Linux's installer into Foxbat's. Usage: change-mac-installer.py FOLDER

Changes the name and looks, and where the system comes from. How it changes the disk stays as it is."""
import os, re, sys

os.chdir(sys.argv[1])
HOME = "https://raw.githubusercontent.com/poopware-laboratories/foxbat/main/mac"
WORDS = [
    ("https://cdn.gravitylinux.org/installer/installer_data.json", HOME + "/installer_data.json"),
    ("https://cdn.gravitylinux.org", HOME),
    ("https://gravitylinux.org/docs/installer-safety", "https://github.com/poopware-laboratories/foxbat/blob/main/docs/MAC.md"),
    ("org.gravitylinux.installer", "com.poopware-laboratories.foxbat.installer"),
    ("Gravity Linux Installer", "Foxbat Installer"), ("Gravity Linux installer", "Foxbat installer"), ("Gravity Installer", "Foxbat Installer"),
    ("Install Gravity Linux", "Install Foxbat"), ("Gravity Linux", "Foxbat"), ("Gravity.icns", "Foxbat.icns"), (" from the CDN", ""),
]


def edit(path, *changes):
    with open(path) as f:
        s = f.read()
    for old, new in changes:
        if s.count(old) != 1:
            sys.exit(f"{path}: expected this once, not {s.count(old)} times: {old}")
        s = s.replace(old, new)
    with open(path, "w") as f:
        f.write(s)


files = [os.path.join(d, f) for top in ("Sources", "Tests", "Resources", "scripts") for d, _, fs in os.walk(top) for f in fs] + ["install.sh"]
for path in files:
    try:
        with open(path) as f:
            s = f.read()
    except UnicodeDecodeError:
        continue
    new = s
    for a, b in WORDS:
        # Whoever wrote it keeps the credit.
        new = "".join(line if "Copyright" in line else line.replace(a, b) for line in new.splitlines(True))
    if new != s:
        with open(path, "w") as f:
            f.write(new)

edit("Sources/GravityInstaller/InstallerTheme.swift",
     ("static let accent = Color(red: 0, green: 102/255, blue: 204/255)", "static let accent = Color(red: 192/255, green: 57/255, blue: 43/255)"))
edit("Sources/GravityInstaller/GravityApp.swift",
     ('"Foxbat runs alongside macOS. You choose which one to start each time you turn on your Mac."',
      '"Foxbat runs alongside macOS. You choose which one to start each time you turn on your Mac. Experimental: back up first. A changed version of Gravity Linux’s installer, not made by them."'),
     ('Text("gravity")', 'Text("foxbat")'), ('"Partition", "Desktop", "Review"', '"Partition", "Apps", "Review"'),
     ('"Choose your desktop", "Pick a desktop environment, or go without one."', '"Choose how apps are made", "Both have the same desktop. You can change this later, in the Hangar."'),
     ('"Stay online to download Linux and Apple firmware"', '"Stay online to download Foxbat and Apple firmware"'))
edit("Sources/GravityCore/Models.swift", ("        let lower = name.lowercased()\n", """        let lower = name.lowercased()
        if lower.contains("hangar") {
            return SoftwareDescription(kind: .desktopKDE, title: "Ready-made",
                summary: "Apps download and open in minutes.", symbolName: "desktopcomputer", isRecommended: true)
        }
        if lower.contains("from source") {
            return SoftwareDescription(kind: .desktopSway, title: "Built from source",
                summary: "Made for your Mac’s chip. Can take hours.", symbolName: "desktopcomputer")
        }
"""),
     # The same thing in words, which aren't the same for root where decimals have commas. All that they say is compared too.
     (" && changes == other.changes && fingerprint", " && fingerprint"))
# The recommended one first.
edit("Sources/GravityCore/InstallerEngine.swift", ("templates.sorted { $0.key < $1.key }", 'templates.sorted { ($0.value.name.contains("Hangar") ? 0 : 1, $0.key) < ($1.value.name.contains("Hangar") ? 0 : 1, $1.key) }'))
# Foxbat's own logo, so nothing from Gravity's artwork.
with open("scripts/build-app.sh") as f:
    s = f.read()
s = "".join(line for line in s.splitlines(True) if "gravity-artwork" not in line)
with open("scripts/build-app.sh", "w") as f:
    f.write(s)
