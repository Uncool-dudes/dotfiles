{ lib, ... }:
{
  # Copied, not symlinked: rcmd rewrites config.yaml whenever a setting changes
  # in its window, which a read-only store path would refuse. In-app changes
  # last until the next switch; `diff ~/.config/rcmd/config.yaml` against this
  # file shows what to bring back into the repo.
  #
  # overrideUserDefaults: true makes the file the whole truth: settings it
  # leaves out reset to defaults instead of keeping values from the plist.
  #
  # No window trigger key: double-tap-and-hold right Control opens the window
  # switcher. ralt never fires (Karabiner turns right Option into right
  # Control), and other free modifiers clash with typing or app shortcuts.
  home.activation.rcmdConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "$HOME/.config/rcmd"
    run install -m 644 ${./rcmd/config.yaml} "$HOME/.config/rcmd/config.yaml"

    # Lenses list what's inside an app (Chrome tabs, Ghostty tabs) for the
    # switcher's search. install, not cp: store files are read-only, and a
    # copied read-only file would block the next switch from overwriting it.
    for lens in ${./rcmd/lenses}/*; do
      dest="$HOME/.config/rcmd/lenses/$(basename "$lens")"
      run mkdir -p "$dest"
      run install -m 644 "$lens/lens.yaml" "$dest/lens.yaml"
      for script in "$lens"/*.js; do
        run install -m 755 "$script" "$dest/$(basename "$script")"
      done
    done
  '';

  # rcmd keeps a per-window-title usage log (targetUsage, capped at 500
  # entries, ~110 KB) in its defaults and has no setting to turn it off. Once
  # full, rcmd 3.8.8 sat at ~90% CPU rewriting it through cfprefsd; clearing
  # it dropped rcmd to idle. Cleared on every switch until upstream fixes it,
  # at the cost of rcmd's most-used ranking. rcmd holds the log in memory and
  # writes it back, so it's quit first and relaunched after.
  home.activation.rcmdClearUsage = lib.hm.dag.entryAfter [ "rcmdConfig" ] ''
    if /usr/bin/defaults read com.lowtechguys.rcmd targetUsage >/dev/null 2>&1; then
      running=false
      if /usr/bin/pgrep -xq rcmd; then
        running=true
        run /usr/bin/osascript -e 'quit app id "com.lowtechguys.rcmd"'
        for _ in 1 2 3 4 5 6 7 8 9 10; do /usr/bin/pgrep -xq rcmd || break; sleep 0.5; done
      fi
      run /usr/bin/defaults delete com.lowtechguys.rcmd targetUsage
      if $running; then run /usr/bin/open -gj -b com.lowtechguys.rcmd; fi
    fi
  '';
}
