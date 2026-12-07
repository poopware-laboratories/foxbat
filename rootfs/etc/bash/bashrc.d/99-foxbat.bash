# Show the account's name rather than ChromiumOS's internal user name.
if [[ $EUID == 1000 && $- == *i* ]]; then
	if [[ -z $FOXBAT_USER ]]; then
		FOXBAT_USER=$(sed -n 's/.*"LastActiveUser": *"\([^@"]*\)[@"].*/\1/p' '/home/chronos/Local State' 2>/dev/null | head -1)
		export FOXBAT_USER=${FOXBAT_USER:-chronos}
	fi
	PS1='\[\e]0;\w\a\]\[\e[1;34m\]${FOXBAT_USER}@\h\[\e[0m\] \w \$ '
fi
# Say hello in a new terminal window, but not in shells started inside it. "touch ~/.hushlogin" turns it off.
if [[ $- == *i* && -t 1 && -z $FOXBAT_HELLO && $TERM != dumb && $TERM != linux && ! -e ~/.hushlogin ]] && command -v fastfetch >/dev/null; then
	export FOXBAT_HELLO=1
	fastfetch
fi
# Say which package a missing command is in, when they have the same name.
if [[ $- == *i* ]]; then
	command_not_found_handle() {
		echo "$1: command not found" >&2
		local p
		for p in /var/db/repos/*/*/"${1//[!A-Za-z0-9_+-]/?}"/; do
			[[ -d $p && $p != */"licenses"/* && $p != */eclass/* && $p != */metadata/* && $p != */profiles/* ]] || continue
			p=${p#/var/db/repos/*/}
			echo "To get it: foxbat install ${p%/}" >&2
		done
		return 127
	}
fi
