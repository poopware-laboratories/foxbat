#!/bin/bash
# Looks for mistakes that stop a script from starting at all.
set -uo pipefail
bad=0
while IFS= read -r f; do
	case "$(head -c 60 "$f" | head -n 1 | tr -d '\0')" in
		'#!'*python*) python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read(), sys.argv[1])' "$f" || bad=1 ;;
		'#!'*bash*|'#!'*/sh*)
			bash -n "$f" || bad=1
			if command -v shellcheck >/dev/null; then shellcheck -S error "$f" || bad=1; fi ;;
		*) case $f in
			*.py) python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read(), sys.argv[1])' "$f" || bad=1 ;;
			*.js) if command -v node >/dev/null; then node --check "$f" || bad=1; fi ;;
			*.json) python3 -m json.tool "$f" >/dev/null || { echo "$f"; bad=1; } ;;
		esac ;;
	esac
done < <(git ls-files -co --exclude-standard | while IFS= read -r f; do [ -f "$f" ] && echo "$f"; done)
exit $bad
