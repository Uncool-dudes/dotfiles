{ pkgs, ... }:
let
  # Both tools only record the latest applied version, so one script reads it
  # and diffs against the migrations dir; MIG_TOOL picks file naming and table.
  migStatus =
    name: tool:
    pkgs.writeShellApplication {
      inherit name;
      derivationArgs.pname = name;
      runtimeInputs = [
        pkgs.postgresql
        pkgs.gnused
        pkgs.gnugrep
        pkgs.coreutils
      ];
      text = ''
        MIG_TOOL=${tool}
      ''
      + builtins.readFile ./scripts/migstatus.sh;
    };
  # One script, two reference sides: schema-parity diffs migrations against a
  # schema.sql, schema-drift diffs them against a live database.
  # pgvector is bundled so schemas that CREATE EXTENSION vector apply.
  schemaCompare =
    name: mode:
    pkgs.writeShellApplication {
      inherit name;
      derivationArgs.pname = name;
      runtimeInputs = [
        (pkgs.postgresql.withPackages (p: [ p.pgvector ]))
        pkgs.coreutils
        pkgs.diffutils
        pkgs.gnused
        pkgs.gnugrep
      ];
      text = ''
        MODE=${mode}
        PARITY_SQL=${./scripts/schema-parity-catalog.sql}
      ''
      + builtins.readFile ./scripts/schema-parity.sh;
    };

  tableWriters = pkgs.writers.writePython3Bin "table-writers" {
    flakeIgnore = [ "E501" ];
  } (builtins.readFile ./scripts/table_writers.py);
in
{
  home.packages = [
    (migStatus "migrate-status" "go-migrate")
    (migStatus "tern-status" "tern")
    (schemaCompare "schema-parity" "parity")
    (schemaCompare "schema-drift" "drift")
    tableWriters
  ];
}
