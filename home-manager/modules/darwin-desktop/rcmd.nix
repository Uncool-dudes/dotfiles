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
}
