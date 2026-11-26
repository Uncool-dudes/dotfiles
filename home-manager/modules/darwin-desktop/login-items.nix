{ lib, pkgs, ... }:
let
  # Launch agents instead of System Settings login items, so the list lives in
  # the repo. Karabiner, Little Snitch and Hazel start their own services and
  # need no entry here.
  # App name -> bundle ID.
  apps = {
    "Alfred 6" = "com.runningwithcrayons.Alfred";
    "Bartender 7" = "com.surteesstudios.Bartender";
    "BetterTouchTool" = "com.hegenberg.BetterTouchTool";
    "CleanShot X" = "pl.maketheweb.cleanshotx";
    "Cling" = "com.lowtechguys.Cling";
    "Clop" = "com.lowtechguys.Clop";
    "Lunar" = "fyi.lunar.Lunar";
    "Mullvad VPN" = "net.mullvad.vpn";
    "OrbStack" = "dev.kdrag0n.MacVirt";
    "PastePal" = "com.onmyway133.PastePal";
    "PopClip" = "com.pilotmoon.popclip";
    "rcmd" = "com.lowtechguys.rcmd";
    "TG Pro" = "com.tunabellysoftware.tgpro";
  };

  # One agent for all apps: home-manager wraps every agent in /bin/sh, so
  # System Settings lists each as "sh", and AssociatedBundleIdentifiers
  # doesn't change that for these agents. One agent keeps it to one entry.
  # -g: don't steal focus at login. -j: launch hidden, so regular apps
  # (OrbStack) don't open a window; no-op for menu-bar-only apps. A missing
  # app is skipped so the rest still open.
  openApps = pkgs.writeShellScript "open-login-apps" ''
    for bundle in ${lib.escapeShellArgs (lib.attrValues apps)}; do
      /usr/bin/open -gj -b "$bundle" || echo "open-login-apps: $bundle not found" >&2
    done
  '';
in
{
  launchd.agents.open-login-apps = {
    enable = true;
    config = {
      ProgramArguments = [ "${openApps}" ];
      RunAtLoad = true;
    };
  };

  # Apps re-add themselves as System Settings login items when their own
  # "launch at login" box gets ticked, which starts them twice alongside the
  # agent above. Items for apps outside `apps` (MEGAsync) are left alone.
  home.activation.dedupeLoginItems = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    existing="$(/usr/bin/osascript -e 'tell application "System Events" to get the name of every login item' 2>/dev/null || true)"
    for app in ${lib.escapeShellArgs (lib.attrNames apps)}; do
      case ", $existing, " in
        *", $app, "*)
          run /usr/bin/osascript -e "tell application \"System Events\" to delete login item \"$app\""
          ;;
      esac
    done
  '';

  # Setting the HTTP handler makes macOS show a confirmation dialog, so only
  # ask when Chrome isn't already the default.
  home.activation.defaultBrowser = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if ! ${pkgs.defaultbrowser}/bin/defaultbrowser | grep -q '^\* chrome$'; then
      run ${pkgs.defaultbrowser}/bin/defaultbrowser chrome
    fi
  '';
}
