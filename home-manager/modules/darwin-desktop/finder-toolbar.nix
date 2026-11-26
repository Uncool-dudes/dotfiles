{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Apps on the toolbar are drop targets: drop a file or folder on one to hand
  # it to that app (compress with Clop, import into DEVONthink, open a Ghostty
  # shell at a folder).
  apps = [
    "/Applications/Clop.app"
    "/Applications/DEVONthink.app"
    "${config.home.homeDirectory}/Applications/Home Manager Apps/Ghostty.app"
  ];

  # Left to right. Each "com.apple.finder.loc " (trailing space is part of the
  # ID) is an app slot; its target sits in "TB Item Plists" keyed by its index
  # in this list.
  leading = [
    "com.apple.finder.BACK"
    "com.apple.finder.SWCH"
    "NSToolbarSpaceItem"
    "com.apple.finder.ARNG"
    "NSToolbarSpaceItem"
    "com.apple.finder.SHAR"
    "com.apple.finder.AirD"
    "com.apple.finder.ACTN"
    "NSToolbarSpaceItem"
  ];
  trailing = [
    "com.aone.keka.KekaFinderIntegration"
    "com.apple.finder.SRCH"
  ];
  identifiers = leading ++ map (_: "com.apple.finder.loc ") apps ++ trailing;

  itemPlists = lib.listToAttrs (
    lib.imap0 (i: path: {
      name = toString (builtins.length leading + i);
      value = {
        _CFURLString = "file://${lib.replaceStrings [ " " ] [ "%20" ] path}/";
        _CFURLStringType = 15;
      };
    }) apps
  );

  toolbar = pkgs.writeText "finder-toolbar.json" (
    builtins.toJSON {
      "TB Display Mode" = 2;
      "TB Icon Size Mode" = 1;
      "TB Is Shown" = 1;
      "TB Size Mode" = 1;
      # What "Customize Toolbar..." offers as its default set; macOS's own.
      "TB Default Item Identifiers" = [
        "com.apple.finder.BACK"
        "com.apple.finder.SWCH"
        "NSToolbarSpaceItem"
        "com.apple.finder.ARNG"
        "NSToolbarSpaceItem"
        "com.apple.finder.SHAR"
        "com.apple.finder.LABL"
        "com.apple.finder.ACTN"
        "NSToolbarSpaceItem"
        "com.apple.finder.SRCH"
        "com.apple.finder.SIRI"
      ];
      "TB Item Identifiers" = identifiers;
      "TB Item Plists" = itemPlists;
    }
  );

  key = "NSToolbar Configuration Browser";
  stamp = "${config.xdg.stateHome}/finder-toolbar.json";
in
{
  # Finder rewrites each app URL into a file-ID bookmark on launch, so the
  # live plist never matches what was written. A stamp of the last applied
  # config decides whether to rewrite, which keeps a normal switch from
  # restarting Finder. Hand edits via "Customize Toolbar..." survive until
  # this config changes.
  home.activation.finderToolbar = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if ! cmp -s ${toolbar} "${stamp}"; then
      dict="$(/usr/bin/plutil -convert xml1 -o - ${toolbar} | sed -n '/^<dict>/,/^<\/dict>/p')"
      run /usr/bin/defaults write com.apple.finder ${lib.escapeShellArg key} "$dict"
      run /usr/bin/killall Finder || true
      run mkdir -p "$(dirname "${stamp}")"
      run install -m 644 ${toolbar} "${stamp}"
    fi
  '';
}
