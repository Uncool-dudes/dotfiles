#!/usr/bin/env zsh
set -euo pipefail

dry=false
yes=false
jobs="-1"
background=false
while [[ "${1:-}" == -* ]]; do
  case "$1" in
    -n|--dry-run) dry=true ;;
    -y|--yes) yes=true ;;
    -j|--jobs) jobs="$2"; shift ;;
    -b|--background) background=true ;;
    *) print -u2 -- "unknown flag: $1"; exit 1 ;;
  esac
  shift
done
q=80
if [[ "${1:-}" == <-> ]]; then
  q="$1"
  shift
fi
dir="${1:-.}"

if $dry; then
  fd -e webp . "$dir" \
    | while IFS= read -r f; do print -r -- "requantize ${f} @ Q=${q}"; done
  exit 0
fi

count=$(fd -e webp . "$dir" | wc -l | tr -d ' ')
if (( count == 0 )); then
  gum style --foreground 2 "nothing to requantize"
  exit 0
fi

if ! $yes; then
  gum confirm "requantize ${count} file(s) to Q=${q} in place?" || exit 1
fi

# parallel already runs one vips per core; vips's own per-core thread pool on
# top of that oversubscribes the CPU and only adds heat.
export VIPS_CONCURRENCY=1
# --background keeps long batches cool and battery-friendly: macOS clamps the
# run to efficiency cores (inherited by parallel's children).
throttle=()
if $background; then
  if [[ "$OSTYPE" == darwin* ]]; then throttle=(taskpolicy -c background); else throttle=(nice -n 19); fi
fi

fd -e webp -0 . "$dir" \
  | gum spin --title "requantizing ${count} file(s)..." -- "${throttle[@]}" parallel --unsafe -0 -j"$jobs" "vips copy {} {.}.tmp.webp'[Q=${q}]' && mv {.}.tmp.webp {}"
