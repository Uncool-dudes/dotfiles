{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Apps whose menu bar icon is switched off in System Settings > Menu Bar >
  # Allow in the Menu Bar. They keep running; only the icon goes. Anything not
  # listed is left as set in System Settings.
  hidden = [
    "org.pqrs.Karabiner-Elements.Settings"
    "com.hegenberg.BetterTouchTool"
    "com.lowtechguys.rcmd"
    "com.lowtechguys.Cling"
    "com.onmyway133.PastePal"
    "com.1password.1password"
    "com.runningwithcrayons.Alfred"
    "com.lowtechguys.Clop"
    "com.pilotmoon.popclip"
    "dev.kdrag0n.MacVirt"
    "mega.mac"
    "com.anthropic.claudefordesktop"
  ];

  # macOS 27 keeps the toggles in `trackedApplications`: a binary plist nested
  # as data, holding a flat [key, value, key, value, ...] array (a Swift
  # dictionary). nix-darwin's defaults options can't express nested data, so
  # patch it here. Prints the new blob as hex, or nothing when already in sync.
  patch = pkgs.writeText "menu-bar-items.py" ''
    import plistlib, sys

    path, hide = sys.argv[1], set(sys.argv[2:])
    prefs = plistlib.load(open(path, "rb"))
    tracked = plistlib.loads(prefs["trackedApplications"])

    seen, changed = set(), []
    for entry in tracked[1::2]:
        bundle = entry["location"]["bundle"]["_0"]
        if bundle not in hide:
            continue
        seen.add(bundle)
        if entry["isAllowed"]:
            entry["isAllowed"] = False
            changed.append(bundle)

    # macOS only tracks an app once it has shown a menu bar item.
    for bundle in sorted(hide - seen):
        print(f"menu-bar-items: {bundle} not tracked yet, skipped", file=sys.stderr)

    # A running app keeps its icon until it relaunches. Not done here: quitting
    # apps mid-switch (1Password, Claude) would interrupt work.
    for bundle in changed:
        print(f"menu-bar-items: relaunch {bundle} to hide its icon", file=sys.stderr)

    if changed:
        print(plistlib.dumps(tracked, fmt=plistlib.FMT_BINARY).hex())
  '';

  domain = "${config.home.homeDirectory}/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter";
in
{
  home.activation.menuBarItems = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -f ${lib.escapeShellArg "${domain}.plist"} ]; then
      blob=$(${pkgs.python3}/bin/python3 -I ${patch} ${lib.escapeShellArg "${domain}.plist"} ${lib.escapeShellArgs hidden})
      if [ -n "$blob" ]; then
        run /usr/bin/defaults write ${lib.escapeShellArg domain} trackedApplications -data "$blob"
        # Control Center caches the toggles; launchd restarts it.
        run /usr/bin/killall ControlCenter
      fi
    fi
  '';
}
