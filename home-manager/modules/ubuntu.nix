# modules/ubuntu.nix
# Ubuntu-specific packages
{ pkgs, ... }: {
  home.packages = [
    pkgs.bandwhich
    pkgs.qview
    # towebp/webpq/tohevc trash originals; macOS ships /usr/bin/trash.
    pkgs.trash-cli
  ];
}
