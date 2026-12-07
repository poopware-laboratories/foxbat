# Show the account's name rather than ChromiumOS's internal user name.
if [[ $EUID == 1000 && $- == *i* ]]; then
	if [[ -z $FOXBAT_USER ]]; then
		FOXBAT_USER=$(sed -n 's/.*"LastActiveUser": *"\([^@"]*\)[@"].*/\1/p' '/home/chronos/Local State' 2>/dev/null | head -1)
		export FOXBAT_USER=${FOXBAT_USER:-chronos}
	fi
	PS1='\[\e]0;\w\a\]\[\e[1;34m\]${FOXBAT_USER}@\h\[\e[0m\] \w \$ '
fi
