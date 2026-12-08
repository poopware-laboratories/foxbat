#!/usr/bin/env python3
"""Foxbat's account page, in place of ChromeOS's page for Google accounts. Also: no Google on the pages for guests and lost passwords.

  account.py     update the one in this computer's Chrome, if it's an older one. (A new ChromiumOS gets it from build.py.)"""
import os, sys
from pathlib import Path
from pak import Pak

HERE = Path(__file__).resolve().parent
CHROME = "/opt/google/chrome/resources.pak"


def put(pak, find, mark=b'id="userCreationDialog"'):
    """find: build.py's. mark: what only the page's HTML has."""
    changed = False

    def replace(rid, change):
        nonlocal changed
        old, comp = pak.get(rid)
        new = change(old.decode()).encode()
        if new != old:
            pak.put(rid, new, comp)
            changed = True

    def page(old):
        return old[:old.index("<style")] + (HERE / "oobe/user_creation.html").read_text() + old[old.index("<!--_html_template_end_-->"):]

    def script(old):
        imp = 'import"//resources/ash/common/cr_elements/cr_input/cr_input.js";'
        if imp not in old:
            old = old.replace("import", imp + "import", 1)
        # The file has to start with this too, so that doing it again changes nothing.
        return old[:old.index("export class UserCreation ")] + (HERE / "oobe/user_creation_class.js").read_text()

    replace(find(pak, mark, b"getTemplate"), page)
    replace(find(pak, b'"user-creation-element"', b"customElements.define(UserCreation.is"), script)

    def guest_page(old):
        if "foxbatGuest" in old:
            return old
        old = swap(old, "</style>", "#termsTitle,#terms,#usageStats{display:none!important}</style>")
        old = swap(old, '<div id="termsTitle">', (HERE / "oobe/guest.html").read_text() + '<div id="termsTitle">')
        return swap(old, '\n        text-key="guestTosAccept"', "")

    def guest_script(old):      # nothing about guests goes to Google
        return old if "usageChecked:{type:Boolean,value:false}" in old else swap(old, "usageChecked:{type:Boolean,value:true}", "usageChecked:{type:Boolean,value:false}")

    def google_page(old):
        a = old.index("<!--foxbat-->" if "<!--foxbat-->" in old else "<oobe-loading-dialog")
        return old[:a] + "<!--foxbat-->" + (HERE / "oobe/google.html").read_text() + old[old.index('<oobe-modal-dialog id="enrollmentNudge">'):]

    def google_script(old):     # never open Google's page, and keep showing the one above
        if "/*foxbat*/" in old:
            return old
        old = swap(old, "this.authenticator.load(AuthMode.DEFAULT,this.authenticatorParams)", "/*foxbat*/this.clearLoadingTimer();this.onLoginUiVisible()")
        old = swap(old, "doReload(){this.authenticator.reload();this.loadingFrameContents=true;this.startLoadingTimer();", "doReload(){this.loadingFrameContents=true;")
        return swap(old, "toggleLoadingUi(isShown){this.loadingFrameContents=isShown}", "toggleLoadingUi(){}")

    replace(find(pak, b'id="guestTosGoogleEulaWebview"', b"getTemplate"), guest_page)
    replace(find(pak, b'initializeLoginScreen("GuestTosScreen")'), guest_script)
    replace(find(pak, b'id="signin-frame-dialog"', b'id="enrollmentNudge"', b"getTemplate"), google_page)
    replace(find(pak, b'initializeLoginScreen("GaiaSigninScreen")'), google_script)
    return changed


def swap(text, old, new):
    if text.count(old) != 1:
        sys.exit(f"Foxbat's account page doesn't fit this Chrome: {old!r}")
    return text.replace(old, new)


def find(pak, *needles):
    hits = []
    for rid in pak.ids:
        # The page and its script are small, and looking inside everything takes long.
        if 200 < len(pak.data[rid]) < 20000 and pak.data[rid][:4] == b"\x28\xb5\x2f\xfd" and all(n in pak.get(rid)[0] for n in needles):
            hits.append(rid)
    if len(hits) != 1:
        sys.exit(f"Foxbat's account page doesn't fit this Chrome: {needles} {hits}")
    return hits[0]


if __name__ == "__main__":
    pak = Pak(CHROME)
    if put(pak, find, b'id="foxbatForm"'):
        st = os.stat(CHROME)
        pak.save(CHROME + ".new")
        os.chown(CHROME + ".new", st.st_uid, st.st_gid)
        os.chmod(CHROME + ".new", st.st_mode & 0o777)
        os.replace(CHROME + ".new", CHROME)     # the running Chrome keeps the old one
        print("account page updated")
