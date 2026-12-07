# Security

Found a hole? Report it privately, with **Security → Report a vulnerability** on this repository's page. Please don't open an issue.

Only the newest release gets fixes.

## What to know before you rely on it

Foxbat is young, and less locked down than ChromeOS:

- **It isn't verified when it starts.** ChromeOS checks its system files; Foxbat can't, because you can change them. Secure Boot has to be off.
- **SELinux doesn't enforce anything.** It's on, but only takes notes.
- **Chromium's testing interface is on**, so that newly installed apps can show up in the launcher. Only root can reach it.
- **It starts from a ChromiumOS test image.** The parts that let people in over the network are closed: sign-in over SSH is limited to the computer itself.
- **Linux apps aren't sandboxed** unless they come from Flathub. An app from Gentoo can read your files, as on any Linux.

Files in your account are encrypted with your password. There's no way back in without it.
