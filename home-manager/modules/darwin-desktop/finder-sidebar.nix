{ config, lib, pkgs, ... }:
let
  home = config.home.homeDirectory;

  # Finder sidebar Favorites, top to bottom. system.defaults has no option for
  # these: they live in a LaunchServices shared file list, which only mysides
  # (or the GUI) can edit.
  favorites = [
    { name = "Applications"; path = "/Applications/"; }
    { name = "Desktop"; path = "${home}/Desktop/"; }
    { name = "Documents"; path = "${home}/Documents/"; }
    { name = "Downloads"; path = "${home}/Downloads/"; }
  ];

  mysides = "${pkgs.mysides}/bin/mysides";

  # Same shape `mysides list` prints, so the live list compares as a string.
  expected = lib.concatMapStrings (f: "${f.name} -> file://${f.path}\n") favorites;
in
{
  # mysides add only appends, so order can't be fixed in place: when the live
  # list differs, clear it and re-add everything. Skipped when it matches, so
  # a normal switch doesn't rewrite the sidebar.
  home.activation.finderSidebar = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    current="$(${mysides} list)"
    if [ "$current" != ${lib.escapeShellArg (lib.removeSuffix "\n" expected)} ]; then
      printf '%s\n' "$current" | sed -n 's/ -> file:.*//p' | while IFS= read -r name; do
        run ${mysides} remove "$name"
      done
      ${lib.concatMapStrings (f: ''
        run ${mysides} add ${lib.escapeShellArg f.name} ${lib.escapeShellArg "file://${f.path}"}
      '') favorites}
    fi
  '';
}
