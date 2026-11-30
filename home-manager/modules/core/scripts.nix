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
    (pkgs.writeScriptBin "ccreset" (builtins.readFile ./scripts/ccreset.zsh))
    # Completion rides along in site-functions, which home-manager puts on fpath.
    (pkgs.runCommand "tunnel" { } ''
      install -Dm755 ${./scripts/tunnel.zsh} $out/bin/tunnel
      install -Dm644 ${./scripts/_tunnel} $out/share/zsh/site-functions/_tunnel
    '')
  ];
}
