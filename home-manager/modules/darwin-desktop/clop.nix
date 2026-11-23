{ config, ... }:
{
  # The cask installs only Clop.app; its CLI ships inside the bundle. Linked
  # out of store so it follows the app as it updates itself. Settings live in
  # modules/darwin/app-preferences.nix.
  home.file.".local/bin/clop".source =
    config.lib.file.mkOutOfStoreSymlink "/Applications/Clop.app/Contents/SharedSupport/ClopCLI";
}
