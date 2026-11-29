{
  config,
  lib,
  pkgs,
  ...
}:
let
  # zoxide has no sync, but atuin records the cwd of every command and syncs
  # that across machines. Directories zoxide doesn't know yet get seeded with
  # their atuin command count as the starting score. Known ones are skipped:
  # `zoxide add --score` increments, so re-adding would inflate them every run.
  zoxideFromAtuin = pkgs.writeShellApplication {
    name = "zoxide-from-atuin";
    runtimeInputs = [
      config.programs.atuin.package
      config.programs.zoxide.package
      pkgs.coreutils
      pkgs.gnugrep
    ];
    text = ''
      # atuin's history commands refuse to run without a shell session id;
      # launchd has no atuin shell hook to set one.
      ATUIN_SESSION="''${ATUIN_SESSION:-$(atuin uuid)}"
      export ATUIN_SESSION

      known="$(zoxide query --list || true)"
      atuin history list --format "{directory}" | sort | uniq -c | while read -r count dir; do
        [ -d "$dir" ] && [ "$dir" != "$HOME" ] || continue
        grep -qxF -- "$dir" <<<"$known" && continue
        zoxide add --score "$count" -- "$dir"
      done
    '';
  };
in
{
  programs.zoxide = {
    enable = true;
    enableZshIntegration = false;
  };

  home.packages = [ zoxideFromAtuin ];

  # Hourly: atuin's daemon syncs every few minutes, so new directories from
  # other machines show up in zoxide within the hour.
  launchd.agents.zoxide-from-atuin = {
    enable = true;
    config = {
      ProgramArguments = [ (lib.getExe zoxideFromAtuin) ];
      StartInterval = 3600;
      RunAtLoad = true;
      StandardOutPath = "/tmp/zoxide-from-atuin.log";
      StandardErrorPath = "/tmp/zoxide-from-atuin.err";
    };
  };
}
