#!/usr/bin/env zsh
set -euo pipefail
source @batchLib@

batch_parse -1 "$@"
set -- "${reply[@]}"
[[ "${1:-}" == -* ]] && { print -u2 -- "unknown flag: $1"; exit 1; }
q=80
if [[ "${1:-}" == <-> ]]; then
  q="$1"
  shift
fi
dir="${1:-.}"

files=(${(0)"$(fd -e webp -0 . "$dir")"})

if $batch_dry; then
  for f in "${files[@]}"; do print -r -- "requantize ${f} @ Q=${q}"; done
  exit 0
fi

if (( ${#files} == 0 )); then
  gum style --foreground 2 "nothing to requantize"
  exit 0
fi

batch_confirm "requantize ${#files} file(s) to Q=${q}, trashing originals?" || exit 1

# parallel already runs one vips per core; vips's own per-core thread pool on
# top of that oversubscribes the CPU and only adds heat.
export VIPS_CONCURRENCY=1

# n=-1 loads every frame; without it vips keeps frame one and an animated
# webp comes back flattened. The temp file is a .webp too, so a failed one
# must go or a rerun picks it up.
batch_run "vips copy {}'[n=-1]' {.}.tmp.webp'[Q=${q}]' && \"\$BATCH_TRASH\" {} && mv {.}.tmp.webp {} \
  || { rm -f {.}.tmp.webp; false; }" "${files[@]}"
