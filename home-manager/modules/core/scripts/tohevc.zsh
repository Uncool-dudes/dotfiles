#!/usr/bin/env zsh
set -euo pipefail
source @batchLib@

# Two jobs, not one per core: the encode runs on the media engine, which
# saturates well before the CPU does.
batch_parse 2 "$@"
set -- "${reply[@]}"
q=55
while [[ "${1:-}" == -* ]]; do
  case "$1" in
    -q|--quality) q="$2"; shift ;;
    *) print -u2 -- "unknown flag: $1"; exit 1 ;;
  esac
  shift
done
dir="${1:-.}"

is_hevc() {
  ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of csv=p=0 "$1" 2>/dev/null \
    | grep -qE '^(hevc|av1)$'
}

files=()
for f in ${(0)"$(fd -e mp4 -0 . "$dir")"}; do
  is_hevc "$f" || files+=("$f")
done

if $batch_dry; then
  for f in "${files[@]}"; do print -r -- "${f} -> hevc @ q=${q}"; done
  exit 0
fi

if (( ${#files} == 0 )); then
  gum style --foreground 2 "nothing to re-encode"
  exit 0
fi

batch_confirm "re-encode ${#files} file(s) to hevc @ q=${q}, trashing originals?" || exit 1

batch_run "ffmpeg -y -v error -i {} -c:v hevc_videotoolbox -tag:v hvc1 -q:v ${q} -c:a copy {.}.tmp.mp4 \
  && \"\$BATCH_TRASH\" {} && mv {.}.tmp.mp4 {} \
  || { rm -f {.}.tmp.mp4; false; }" "${files[@]}"
