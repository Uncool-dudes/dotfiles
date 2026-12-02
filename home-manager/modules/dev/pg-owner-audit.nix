{ pkgs, ... }:
let
  pgOwnerAudit = pkgs.writeShellApplication {
    name = "pg-owner-audit";
    derivationArgs.pname = "pg-owner-audit";
    runtimeInputs = [
      pkgs.postgresql
      pkgs.gawk
      pkgs.coreutils
      pkgs.gnused
    ];
    text = builtins.readFile ./scripts/pg-owner-audit.sh;
  };
in
{
  home.packages = [ pgOwnerAudit ];
}
