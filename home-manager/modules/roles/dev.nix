{ ... }:
{
  imports = [
    ../dev/git.nix
    ../dev/gh.nix
    ../dev/lazygit.nix
    ../dev/ssh.nix
    ../dev/lazydocker.nix
    ../dev/dev-languages.nix
    ../dev/db-migrations.nix
    ../dev/river-status.nix
    ../dev/pg-owner-audit.nix
  ];
}
