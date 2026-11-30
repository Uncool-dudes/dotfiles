#!/usr/bin/env zsh
# Claude Code plan usage: each rate-limit window's utilization against how much
# of the window has passed, so pace is visible before the limit hits.
#   ccreset          boxed report, coloured green/yellow/red by pace
#   ccreset --json   raw API response
# 7d windows judge pace by awake time, skipping the nightly
# CC_SLEEP_START..CC_SLEEP_END local hours (default 1-9): quota isn't spent
# asleep, so plain elapsed time overstates the budget left.
# Reads the OAuth token Claude Code keeps in the login keychain and calls the
# undocumented endpoint behind /usage, so any CLI update can break it.
set -uo pipefail
zmodload zsh/datetime

creds=$(security find-generic-password -s "Claude Code-credentials" -w 2>/dev/null) || {
  print -u2 "ccreset: no Claude Code credentials in keychain (log in via claude)"
  exit 1
}
IFS=$'\t' read -r tok expires < <(jq -r '.claudeAiOauth | [.accessToken // "", .expiresAt // 0] | @tsv' <<<"$creds")
# Only Claude Code refreshes the token; an expired one just yields a 401.
if [[ -z $tok ]] || (( expires / 1000 < EPOCHSECONDS )); then
  print -u2 "ccreset: OAuth token expired, start claude once to refresh it"
  exit 1
fi

fetch=(xh --check-status --ignore-stdin -b GET https://api.anthropic.com/api/oauth/usage
  "Authorization:Bearer $tok" "anthropic-beta:oauth-2025-04-20")
if [[ -t 1 ]]; then
  json=$(gum spin --spinner dot --title "Fetching usage…" --show-output -- $fetch)
else
  json=$($fetch)
fi || { print -u2 "ccreset: usage request failed"; exit 1; }

if [[ ${1:-} == --json ]]; then
  print -r -- $json
  exit
fi

report=$(jq -r \
  --argjson color "$([[ -t 1 ]] && print true || print false)" \
  --argjson ss "$(( ${CC_SLEEP_START:-1} * 3600 ))" \
  --argjson se "$(( ${CC_SLEEP_END:-9} * 3600 ))" '
  def ts: sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdateiso8601;
  def dur:
    ([., 0] | max | floor) as $s
    | ($s / 86400 | floor) as $d
    | (($s % 86400) / 3600 | floor) as $h
    | (($s % 3600) / 60 | floor) as $m
    | if $d > 0 then "\($d)d \($h)h"
      elif $h > 0 then "\($h)h \($m)m"
      else "\($m)m" end;
  def clamp: [[., 0] | max, 100] | min;
  def c($code): if $color then "\u001b[\($code)m\(.)\u001b[0m" else . end;

  # seconds of night in [0, x) within one local day
  def nightcum($x):
    if $ss < $se then ([[$x, $ss] | max, $se] | min) - $ss
    else ([$x, $se] | min) + ([0, $x - $ss] | max) end;
  (if $ss < $se then $se - $ss else 86400 - $ss + $se end) as $nl
  # awake seconds since epoch; localtime|mktime takes the UTC offset per
  # timestamp, so a DST change inside the window is counted right
  | def awake($t):
      ($t | localtime | mktime) as $L
      | ($L / 86400 | floor) as $d
      | ($L - $d * 86400) as $r
      | $d * (86400 - $nl) + ($r - nightcum($r));

  # 20 cells of utilization, with a marker where on-pace usage would be
  def bar($u; $pace; $col):
    ($u / 5 | floor) as $f
    | ([$pace / 5 | floor, 19] | min) as $m
    | [range(20)
       | if . == $m then "┃" | c("1")
         elif . < $f then "█" | c($col)
         else "░" | c("2") end]
    | join("");

  # Windows are discovered rather than hardcoded, so per-model ones
  # (seven_day_opus, ...) show up whenever the API includes them.
  [ to_entries[]
    | select(.value | type == "object" and (.resets_at | type) == "string")
    | (if .key | startswith("five_hour") then 18000
       elif .key | startswith("seven_day") then 604800
       else empty end) as $len
    | (.value.resets_at | ts) as $end
    | ((now - ($end - $len)) / $len * 100 | clamp) as $el
    | (if $len > 86400 then
         (awake(now) - awake($end - $len)) / (awake($end) - awake($end - $len)) * 100 | clamp
       else null end) as $aw
    | (.value.utilization // 0) as $u
    | ($aw // $el) as $pace
    | { label: (.key | sub("^five_hour"; "5h") | sub("^seven_day"; "7d") | gsub("_"; " ")),
        $u, $el, $aw, $end, $pace,
        clock: (if $len > 86400 then "%a %H:%M" else "%H:%M" end),
        col: (if $u >= 100 or $u > $pace + 10 then "31" elif $u > $pace then "33" else "32" end) }
  ] as $rows
  | if $rows == [] then error("no usage windows in response") else . end
  | ($rows | map(.label | length) | max) as $w
  | $rows[] as $r
  | ($r.label + " " * ($w - ($r.label | length) + 2))
    + bar($r.u; $r.pace; $r.col) + "  "
    + ("\($r.u | floor)% used" | c($r.col))
    + " · \($r.el | floor)% elapsed"
    + (if $r.aw then " (\($r.aw | floor)% awake)" else "" end)
    + " · resets \($r.end | strflocaltime($r.clock))"
    + " (in \($r.end - now | dur))"
' <<<"$json") || exit 1

if [[ -t 1 ]]; then
  gum style --border rounded --padding "0 1" --border-foreground 212 -- $report
else
  print -r -- $report
fi
