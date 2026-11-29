typeset -U path fpath cdpath manpath

autoload -Uz add-zsh-hook

# ── Safety nets ──────────────────────────────────────────────────
export FUNCNEST=1000

# ── Command timing/memory reports ───────────────────────────────
REPORTTIME=10
REPORTMEMORY=102400
TIMEFMT='%J  %U user %S system %P cpu %*E total'

# ── Autosuggestions ──────────────────────────────────────────────
ZSH_AUTOSUGGEST_USE_ASYNC=1
ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=100

# ── Keybinds (emacs mode - vi mode trial ended) ───────────────────
bindkey -e
bindkey -M emacs '^R' atuin-search
bindkey -M emacs '^T' fzf-file-widget
bindkey -M emacs '^G' _navi_widget
bindkey -M emacs '\es' sesh-sessions
bindkey -M emacs '\ec' fzf-cd-widget
bindkey -M emacs '\ee' edit-command-line
bindkey -r '^X^E'
bindkey -M emacs ' ' magic-space

function clear-screen-or-self-insert() {
  if [[ -z $BUFFER ]]; then
    zle clear-screen
  else
    zle self-insert
  fi
}
zle -N clear-screen-or-self-insert
bindkey -M viins '/' clear-screen-or-self-insert
bindkey -M emacs '/' clear-screen-or-self-insert
bindkey -M viins '\ek' clear-screen

function copy-buffer-to-clipboard() {
  print -rn -- "$BUFFER" | pbcopy
  zle -M "copied to clipboard"
}
zle -N copy-buffer-to-clipboard
bindkey -M viins '\ey' copy-buffer-to-clipboard
bindkey -M vicmd '\ey' copy-buffer-to-clipboard
bindkey -M emacs '\ey' copy-buffer-to-clipboard
bindkey -M vicmd '\ek' clear-screen
bindkey -M emacs '\ek' clear-screen

# ── fzf-tab ──────────────────────────────────────────────────────
zstyle ':completion:*:git-checkout:*' sort false
zstyle ':completion:*' menu no
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza --tree --level=2 --icons --color=always $realpath'
zstyle ':fzf-tab:*' fzf-flags --height=40% --layout=reverse --border

# ── Functions ────────────────────────────────────────────────────
function gcd() { cd "$(ghq list --full-path | fzf --height 40%)" }
# ghq has no post-clone hook, so new repos get registered here: for background
# `git maintenance` (see git.nix for why the list lives in maintenance.inc) and
# in zoxide. Repos zoxide already knows are skipped, since `zoxide add` bumps
# the score and would skew frecency on every re-run.
function ghq-register() {
  local repo
  local -A known
  for repo in ${(f)"$(zoxide query --list 2>/dev/null)"}; do known[$repo]=1; done
  for repo in $(command ghq list --full-path); do
    git -C "$repo" maintenance register --config-file ~/.config/git/maintenance.inc 2>/dev/null
    (( ${+known[$repo]} )) || zoxide add -- "$repo"
  done
}
function ghq() {
  command ghq "$@" || return
  [[ $1 == (get|create) ]] && ghq-register
  return 0
}
function y() {
  local target="$PWD"
  local -a rest=("$@")
  if [[ $# -gt 0 && "$1" != -* ]]; then
    if [[ -d "$1" ]]; then
      target="$1"
      rest=("${@:2}")
    else
      local match
      if match="$(zoxide query -- "$1" 2>/dev/null)"; then
        target="$match"
        rest=("${@:2}")
      fi
      # no zoxide match: fall through, pass args to yazi as-is
    fi
  fi
  local tmp
  tmp="$(mktemp -t yazi-cwd.XXXXXX)"
  yazi "$target" --cwd-file="$tmp" "${rest[@]}"
  local cwd
  cwd="$(cat -- "$tmp")"
  [[ -n "$cwd" && "$cwd" != "$PWD" ]] && cd -- "$cwd"
  rm -f -- "$tmp"
}
function rvim() {
  local host="$1" path="${2:-}"
  nvim "scp://${host}/${path}"
}
function mkcd() {
  if [[ -z "$1" ]]; then
    echo "usage: mkcd <dir>" >&2
    return 1
  fi
  mkdir -p -- "$1" && cd -- "$1"
}
_auto_ls_on_cd() { eza }
add-zsh-hook chpwd _auto_ls_on_cd

# ── Cached eval ──────────────────────────────────────────────────
# Staleness is keyed on the PATH location plus the resolved store path, not
# mtime - nix store files all carry epoch 1970 mtimes, so "cache -ot bin"
# never fires on a version bump. The PATH location is part of the key because
# some tools (starship) embed their profile path in the generated script, so
# a profile layout change with an unchanged store path must still regenerate.
_cache_eval() {
  local name="$1"
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/${name}.zsh"
  local stamp="${cache}.path"
  local bin="${commands[$name]:-$(whence $name 2>/dev/null)}"
  [[ -z "$bin" ]] && return
  local resolved="${bin:A}"
  local key="${bin} ${resolved}"
  if [[ ! -f "$cache" || ! -f "$stamp" || "$(<$stamp)" != "$key" ]]; then
    mkdir -p "${cache:h}"
    "$resolved" "${@:2}" > "$cache" 2>/dev/null
    print -r -- "$key" > "$stamp"
  fi
  [[ -f "$cache" ]] && source "$cache"
}

_cache_eval fnm     env --use-on-cd --shell zsh
_cache_eval fzf     --zsh
_cache_eval zoxide  init zsh --cmd cd
_cache_eval direnv  hook zsh
_cache_eval atuin   init zsh
_cache_eval starship init zsh
_cache_eval navi    widget zsh

zsh-defer _cache_eval chezmoi completion zsh
zsh-defer _cache_eval pnpm    completion zsh
zsh-defer _cache_eval sesh    completion zsh
zsh-defer _cache_eval loadout completion zsh

# ── sesh picker (outside tmux) ───────────────────────────────────
function sesh-sessions() {
  {
    exec </dev/tty
    exec <&1
    local session
    session=$(sesh list -t -c | fzf --height 40% --reverse --border-label ' sesh ' --border --prompt '⚡  ' \
      --header '  ^d kill tmux session' \
      --bind 'ctrl-d:execute(tmux kill-session -t {} 2>/dev/null)+reload(sesh list -t -c)')
    zle reset-prompt > /dev/null 2>&1 || true
    [[ -z "$session" ]] && return
    sesh connect $session
  }
}
zle     -N             sesh-sessions
bindkey -M emacs '\es' sesh-sessions
bindkey -M vicmd '\es' sesh-sessions
bindkey -M viins '\es' sesh-sessions

# ── Postgres / AlloyDB ───────────────────────────────────────────
# Starts the ssh tunnel (127.0.0.1:5432 -> AlloyDB) and waits for it to bind.
# Not `autossh -f`: -f forces AUTOSSH_GATETIME=0, so a first-connect failure
# retries forever in silence, and each extra call adds another looping daemon.
# BatchMode keeps ssh from blocking on a tty prompt it can't show in background.
function alloydb() {
  local log="${XDG_CACHE_HOME:-$HOME/.cache}/alloydb-tunnel.log"
  if lsof -nP -iTCP:5432 -sTCP:LISTEN >/dev/null; then
    echo 'alloydb tunnel already up on :5432'
    return 0
  fi
  if pgrep -f 'autossh.* alloydb$' >/dev/null; then
    echo "alloydb: autossh running but :5432 not bound; see $log, stop with: pkill -f 'autossh.* alloydb\$'" >&2
    return 1
  fi
  mkdir -p "${log:h}"
  AUTOSSH_GATETIME=30 autossh -M 0 -N -o BatchMode=yes alloydb >|"$log" 2>&1 &!
  local i
  for i in {1..20}; do
    if lsof -nP -iTCP:5432 -sTCP:LISTEN >/dev/null; then
      echo 'alloydb tunnel up on :5432'
      return 0
    fi
    sleep 0.5
  done
  echo "alloydb: tunnel not up after 10s" >&2
  tail -n 20 "$log" >&2
  return 1
}

function pgc() {
  local svc="$1" db="$2"
  local user
  user=$(awk -v s="[$svc]" '$0==s{f=1;next} /^\[/{f=0} f && /^user=/{sub(/^user=/,"");print;exit}' ~/.pg_service.conf)
  if [[ -z "$db" ]]; then
    pgcli "postgresql:///?service=$svc&user=$user"
  else
    pgcli "postgresql:///?service=$svc&dbname=$db&user=$user"
  fi
}
_pgc() {
  local -a services dbs
  services=(${(f)"$(grep -oE '^\[[^]]+\]' ~/.pg_service.conf 2>/dev/null | tr -d '[]')"})
  dbs=(
    staging_gamma_ats staging_gamma_auth staging_gamma_calendar staging_gamma_candidate
    staging_gamma_chatbroker staging_gamma_hiring staging_gamma_llm staging_gamma_meet
    staging_gamma_notification staging_gamma_admin staging_gamma_recruiter staging_gamma_resource
    staging_gamma_source staging_gamma_wsht staging_gamma_wshtqueue
    prod_gamma_ats prod_gamma_auth prod_gamma_calendar prod_gamma_candidate
    prod_gamma_chatbroker prod_gamma_hiring prod_gamma_llm prod_gamma_meet
    prod_gamma_notification prod_gamma_admin prod_gamma_recruiter prod_gamma_resource
    prod_gamma_source prod_gamma_wsht prod_gamma_wshtqueue
  )
  case $CURRENT in
    2) _describe 'service' services ;;
    3) _describe 'database' dbs ;;
  esac
}
compdef _pgc pgc

# ── fzf: live ripgrep search ─────────────────────────────────────
function rgf() {
  local rg_cmd='rg --column --line-number --no-heading --color=always --smart-case -- {q}'
  fzf --ansi --disabled --query "${*:-}" \
    --bind "start:reload:$rg_cmd" \
    --bind "change:reload:sleep 0.1; $rg_cmd || true" \
    --delimiter : \
    --preview 'bat --color=always --style=numbers --highlight-line {2} {1}' \
    --preview-window 'up,60%,border-rounded,+{2}+3/3,~3' \
    --bind "enter:become($EDITOR {1} +{2})"
}

# ── fzf: ssh host picker ─────────────────────────────────────────
function sshf() {
  local hosts
  hosts=$(
    {
      grep -iE '^\s*host(name)?\s' ~/.ssh/config 2>/dev/null \
        | awk '{for(i=2;i<=NF;i++) print $i}' | grep -v '[*?]'
      grep -oE '^[^#, ]+' ~/.ssh/known_hosts 2>/dev/null | tr -d '[]'
      grep -vE '^\s*#|^\s*(0\.0\.0\.0|127\.0\.0\.1)' /etc/hosts 2>/dev/null \
        | awk '{for(i=2;i<=NF;i++) print $i}'
    } | sort -u
  )
  local selected
  selected=$(print -r -- "$hosts" | fzf --multi --reverse \
    --header 'ctrl-y: copy selected hostnames' \
    --preview 'dig +short {} 2>/dev/null' \
    --bind 'ctrl-y:execute-silent(print -rl -- {+} | tr "\n" " " | pbcopy)+bell')
  [[ -z "$selected" ]] && return

  local -a selected_hosts=(${(f)selected})
  if (( ${#selected_hosts} == 1 )); then
    ssh "${selected_hosts[1]}"
  elif [[ -n "$TMUX" ]]; then
    tmux new-window -n ssh-multi "ssh ${selected_hosts[1]}"
    local host
    for host in "${selected_hosts[@]:1}"; do
      tmux split-window -t ssh-multi "ssh $host"
      tmux select-layout -t ssh-multi tiled
    done
    tmux set-window-option -t ssh-multi synchronize-panes on
  else
    print -rl -- "${selected_hosts[@]/#/ssh }"
  fi
}

# ── loadout ──────────────────────────────────────────────────────
# claude starts through loadout, so a repo's profile settings, MCP servers and
# skills apply; with no profile it is plain claude. Defined only when the
# installed loadout knows --optional, so an older build can never break claude.
# Entering a repo also syncs its skills, quietly, once per repo.
if (( $+commands[loadout] )) && [[ $(loadout exec --help 2>/dev/null) == *--optional* ]]; then
  # DO_NOT_TRACK stays set for other tools, but Claude Code treats it as a
  # telemetry opt-out that also stops feature-flag fetching, which the
  # advisor tool needs.
  claude() { env -u DO_NOT_TRACK loadout exec --optional -- "$@" }
  autoload -Uz add-zsh-hook
  _loadout_chpwd() {
    local top
    top=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
    [[ $top == ${_loadout_last:-} ]] && return 0
    _loadout_last=$top
    loadout sync --quiet --optional
  }
  add-zsh-hook chpwd _loadout_chpwd
fi

# ── gcloud ───────────────────────────────────────────────────────
local _gcloud_sdk="/opt/homebrew/share/google-cloud-sdk"
[[ -f "$_gcloud_sdk/path.zsh.inc" ]] && source "$_gcloud_sdk/path.zsh.inc"
[[ -f "$_gcloud_sdk/completion.zsh.inc" ]] && zsh-defer source "$_gcloud_sdk/completion.zsh.inc"


# Keep the Mac awake with the lid closed (remote sessions), then sleep normally
# again after a timer. SleepDisabled is global and survives reboots, so the
# timer is the safety net; it also stops early below 20% on battery, the
# forgot-it-in-a-bag case. sudo -n relies on the NOPASSWD rule in
# modules/darwin/system.nix.
function lidwake() {
  local pidfile=${XDG_STATE_HOME:-$HOME/.local/state}/lidwake.pid secs spec=${1:-30m}
  case $spec in
    status) pmset -g | rg -q 'SleepDisabled\s+1' && print on || print off; return ;;
    off) secs=0 ;;
    <->m) secs=$(( ${spec%m} * 60 )) ;;
    <->h) secs=$(( ${spec%h} * 3600 )) ;;
    *) print -u2 "usage: lidwake [30m|2h|off|status]"; return 1 ;;
  esac

  [[ -f $pidfile ]] && kill "$(<$pidfile)" 2>/dev/null
  rm -f $pidfile
  if (( secs == 0 )); then
    sudo -n pmset -a disablesleep 0
    return
  fi

  sudo -n pmset -a disablesleep 1 || return
  mkdir -p ${pidfile:h}
  nohup zsh -fc '
    zmodload zsh/datetime
    end=$(( EPOCHSECONDS + $1 ))
    while (( EPOCHSECONDS < end )); do
      sleep 60
      batt=$(pmset -g batt)
      [[ $batt == *"Battery Power"* && $batt =~ "([0-9]+)%" ]] && (( match[1] < 20 )) && break
    done
    sudo -n pmset -a disablesleep 0
    rm -f $2
  ' lidwake $secs $pidfile >/dev/null 2>&1 &
  print $! >$pidfile
  disown
  print "lid wake on until $(date -v+${secs}S +%H:%M)"
}
