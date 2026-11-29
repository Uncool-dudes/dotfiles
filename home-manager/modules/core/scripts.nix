{ pkgs, ... }:
let
  # The batch scripts source one shared runner; the store path is spliced in
  # since writeScriptBin copies each script alone.
  batchScript =
    name:
    pkgs.writeScriptBin name (
      builtins.replaceStrings [ "@batchLib@" ] [ "${./scripts/batch.zsh}" ] (
        builtins.readFile ./scripts/${name}.zsh
      )
    );
in
{
  home.packages = [
    (batchScript "towebp")
    (batchScript "webpq")
    (batchScript "tohevc")
    (pkgs.writeScriptBin "wt" (builtins.readFile ./scripts/wt.zsh))
    (pkgs.writeScriptBin "tunnel" (builtins.readFile ./scripts/tunnel.zsh))
  ];
}
