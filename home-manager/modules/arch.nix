# modules/arch.nix
# Arch Linux / Hyprland-specific packages
{ pkgs, ... }: {
  home.packages = with pkgs; [
    bandwhich
    hyprlauncher
    qview
    # towebp/webpq/tohevc trash originals; macOS ships /usr/bin/trash.
    trash-cli
    wireplumber
  ];
}
