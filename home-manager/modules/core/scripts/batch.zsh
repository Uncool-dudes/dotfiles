# Shared runner for the batch media scripts (towebp, webpq, tohevc). Each
# script owns its file list and per-file command; this owns the flags,
# confirm, progress, trash and failure report, so the three can't drift.

# Originals go to the trash, not rm: thousands of lossy re-encodes deserve an
# undo. Job commands call "$BATCH_TRASH" {}.
if [[ "$OSTYPE" == darwin* ]]; then export BATCH_TRASH=trash; else export BATCH_TRASH=trash-put; fi

# Parses -n/-y/-j/-b into batch_* globals; everything else (the script's own
# flags and positionals) is left in reply, in order.
# $1 is the default job count, e.g. -1 for one per core but one.
batch_parse() {
  batch_dry=false
  batch_yes=false
  batch_jobs=$1
  batch_throttle=()
  shift
  reply=()
  local background=false
  while (( $# )); do
    case "$1" in
      -n|--dry-run) batch_dry=true ;;
      -y|--yes) batch_yes=true ;;
      -j|--jobs) batch_jobs="$2"; shift ;;
      -b|--background) background=true ;;
      *) reply+=("$1") ;;
    esac
    shift
  done
  # --background keeps long batches cool and battery-friendly: macOS clamps
  # the run to efficiency cores (inherited by parallel's children).
  if $background; then
    if [[ "$OSTYPE" == darwin* ]]; then batch_throttle=(taskpolicy -c background); else batch_throttle=(nice -n 19); fi
  fi
}

batch_confirm() {
  $batch_yes || gum confirm "$1"
}

# Runs job (a GNU parallel command template over {}) on each file, with a
# progress bar. Returns 1 and lists the failures if any job exits non-zero.
# Usage: batch_run <job> <file>...
batch_run() {
  local job=$1
  shift
  local fails
  fails=$(mktemp)
  # Each failing job appends its input: parallel's exit code only says how
  # many failed, not which.
  printf '%s\0' "$@" \
    | "${batch_throttle[@]}" parallel --bar --unsafe -0 -j"$batch_jobs" \
      "{ ${job}
} || printf '%s\n' {} >>${(q)fails}" \
    || true
  local -a failed=(${(f)"$(<$fails)"})
  rm -f "$fails"
  if (( ${#failed} )); then
    gum style --foreground 1 "${#failed} of $# failed:"
    print -rl -- "${failed[@]}"
    return 1
  fi
  gum style --foreground 2 "done: $# file(s)"
}
