{ lib, pkgs, ... }:
let
  # Keys merged into PastePal's own settings file; anything not listed stays
  # as set in the app. Arrays replace the app's list outright.
  settings = {
    # Shared history with the iPhone/iPad app over iCloud.
    enablesSync = true;
    ignoreApps = map (url: { inherit url; }) [
      "file:///Applications/1Password.app/"
      "file:///System/Library/CoreServices/Applications/Keychain%20Access.app/"
      "file:///System/Applications/Passwords.app/"
    ];
    ignoreConfidential = true;
    ignoreTransient = true;
    ignoreGeneratedContent = true;
    keepPeriod = "sixMonth";
  };

  managed = pkgs.writeText "pastepal-settings.json" (builtins.toJSON settings);
  jq = "${pkgs.jq}/bin/jq";
  file = "$HOME/Library/Containers/com.onmyway133.PastePal/Data/Library/Application Support/com.onmyway133.PastePal/Default/preference";
in
{
  # PastePal has no config import, URL route or scripting for settings, only
  # this JSON in its sandbox container. It keeps settings in memory and writes
  # them back on quit, so the app is quit before the merge and relaunched
  # after. Skipped when the file already matches, so a normal switch leaves a
  # running PastePal alone.
  home.activation.pastepalSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    pref="${file}"
    if [ ! -f "$pref" ]; then
      echo "PastePal settings not found; launch PastePal once, then switch again" >&2
    elif ! ${jq} -e --slurpfile m ${managed} '. == (. * $m[0])' "$pref" >/dev/null; then
      running=false
      if /usr/bin/pgrep -xq PastePal; then
        running=true
        run /usr/bin/osascript -e 'tell application id "com.onmyway133.PastePal" to quit'
        for _ in 1 2 3 4 5 6 7 8 9 10; do /usr/bin/pgrep -xq PastePal || break; sleep 0.5; done
      fi
      tmp="$(mktemp)"
      ${jq} --slurpfile m ${managed} '. * $m[0]' "$pref" > "$tmp"
      run mv "$tmp" "$pref"
      if $running; then run /usr/bin/open -gj -b com.onmyway133.PastePal; fi
    fi
  '';
}
