{ lib, pkgs, ... }:
let
  # Launch agents instead of System Settings login items, so the list lives in
  # the repo. Karabiner, Little Snitch and Hazel start their own services and
  # need no entry here.
  # App name -> bundle ID.
  apps = {
    "Alfred 6" = "com.runningwithcrayons.Alfred";
    "BetterTouchTool" = "com.hegenberg.BetterTouchTool";
    "CleanShot X" = "pl.maketheweb.cleanshotx";
    "Cling" = "com.lowtechguys.Cling";
    "Clop" = "com.lowtechguys.Clop";
    "Lunar" = "fyi.lunar.Lunar";
    "Mullvad VPN" = "net.mullvad.vpn";
    "OrbStack" = "dev.kdrag0n.MacVirt";
    "PopClip" = "com.pilotmoon.popclip";
    "rcmd" = "com.lowtechguys.rcmd";
    "TG Pro" = "com.tunabellysoftware.tgpro";
  };

  agentName = app: "open-" + lib.toLower (lib.replaceStrings [ " " ] [ "-" ] app);

  openAtLogin = app: bundleId: {
    name = agentName app;
    value = {
      enable = true;
      config = {
        # -g: launch in the background without stealing focus at login.
        ProgramArguments = [
          "/usr/bin/open"
          "-g"
          "-b"
          bundleId
        ];
        RunAtLoad = true;
        # home-manager runs every agent through /bin/sh, so without this the
        # Login Items pane lists each one as "sh". This attributes the agent
        # to the app, so it shows the app's name and icon instead.
        AssociatedBundleIdentifiers = [ bundleId ];
      };
    };
  };
in
{
  launchd.agents = lib.mapAttrs' openAtLogin apps;

  # Setting the HTTP handler makes macOS show a confirmation dialog, so only
  # ask when Chrome isn't already the default.
  home.activation.defaultBrowser = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if ! ${pkgs.defaultbrowser}/bin/defaultbrowser | grep -q '^\* chrome$'; then
      run ${pkgs.defaultbrowser}/bin/defaultbrowser chrome
    fi
  '';
}
