{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages = [
    # Encrypted secrets in git (ratchio/deploy): sops edits the files, age holds the key.
    pkgs.sops
    pkgs.age
  ]
  # Darwin gets `op` from the 1password-cli cask instead: Alfred's 1Password
  # workflow runs `env op`, and Alfred's script PATH covers /opt/homebrew/bin
  # but not ~/.nix-profile/bin.
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    pkgs._1password-cli
  ];

  # sops looks in os.UserConfigDir, ~/Library/Application Support on macOS; same XDG path on
  # every machine instead.
  home.sessionVariables.SOPS_AGE_KEY_FILE = "${config.xdg.configHome}/sops/age/keys.txt";
}
