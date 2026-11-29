1:{ pkgs, ... }:
2:let
3:  # The batch scripts source one shared runner; the store path is spliced in
4:  # since writeScriptBin copies each script alone.
5:  batchScript =
6:    name:
7:    pkgs.writeScriptBin name (
8:      builtins.replaceStrings [ "@batchLib@" ] [ "${./scripts/batch.zsh}" ] (
9:        builtins.readFile ./scripts/${name}.zsh
10:      )
11:    );
12:in
13:{
14:  home.packages = [
15:    (batchScript "towebp")
16:    (batchScript "webpq")
17:    (batchScript "tohevc")
18:    (pkgs.writeScriptBin "wt" (builtins.readFile ./scripts/wt.zsh))
20:  ];
21:}
