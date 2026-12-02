#!/usr/bin/env bash
# ~/work places its own files into project checkouts; see ~/work/links.
[ -x "$HOME/work/link.sh" ] || exit 0
"$HOME/work/link.sh"
