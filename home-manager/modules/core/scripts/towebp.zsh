#!/usr/bin/env zsh
set -euo pipefail
source @batchLib@

batch_parse -1 "$@"
set -- "${reply[@]}"
[[ "${1:-}" == -* ]] && { print -u2 -- "unknown flag: $1"; exit 1; }
dir="${1:-.}"

files=(${(0)"$(fd -e jpg -e jpeg -e png -e gif -e bmp -e tiff -0 . "$dir")"})

if $batch_dry; then
  for f in "${files[@]}"; do print -r -- "${f} -> ${f:r}.webp"; done
  exit 0
fi

if (( ${#files} == 0 )); then
  gum style --foreground 2 "nothing to convert"
  exit 0
fi

batch_confirm "convert ${#files} file(s) to webp and trash originals?" || exit 1

# parallel already runs one encoder per core; vips's own per-core thread pool
# on top of that (BMP path) oversubscribes the CPU and only adds heat.
export VIPS_CONCURRENCY=1

# libwebp's own tools over vips: same encoder, but vips spends ~25ms per
# process loading its plugins, ~30% of a batch's wall time. -metadata all
# keeps EXIF (orientation included); cwebp drops it by default. gif2webp keeps
# animation (cwebp would take frame one) and needs -lossy, as it defaults to
# lossless. cwebp can't read BMP, so that falls back to vips.
# Method/effort 2 halves encode time vs the default 4 for ~6% larger files at
# the same SSIM. Faster AVIF was rejected: similar speed, but not every
# Windows 10 / Linux viewer opens it.
batch_run 'case {} in
    *.[gG][iI][fF]) gif2webp -quiet -lossy -m 2 -metadata all {} -o {.}.webp ;;
    *.[bB][mM][pP]) vips copy {} {.}.webp"[effort=2]" ;;
    *) cwebp -quiet -m 2 -metadata all {} -o {.}.webp ;;
  esac && "$BATCH_TRASH" {}' "${files[@]}"
