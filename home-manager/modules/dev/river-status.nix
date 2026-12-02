{ pkgs, ... }:
{
  home.packages = [
    (pkgs.writeShellApplication {
      name = "river-status";
      derivationArgs.pname = "river-status";
      runtimeInputs = [
        pkgs.postgresql
        pkgs.coreutils
      ];
      text = builtins.readFile ./scripts/river-status.sh;
    })
  ];
}
