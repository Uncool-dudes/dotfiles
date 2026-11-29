# Single source of truth for color theming. Swap schemes by changing
# `theme.active` (see themes/schemes/*.nix for available scheme names and to
# add new ones). Consumers that stylix can't target directly (k9s, eza, jq,
# tealdeer - no stylix module for them) read `config.theme.colors.baseXX.hex`
# / `.rgb` instead of hardcoding hex.
{ lib, config, ... }:
let
  oxocarbon-dark = import ../../themes/schemes/oxocarbon-dark.nix;
  schemes = {
    inherit oxocarbon-dark;
    # OLED panel: pure black bg leaves pixels off. Old bg moves up to bgAlt
    # so panels/statuslines still separate from the background.
    oxocarbon-oled = oxocarbon-dark // {
      scheme = "Oxocarbon OLED";
      base00 = {
        hex = "000000";
        rgb = {
          r = 0;
          g = 0;
          b = 0;
        };
      };
      base01 = oxocarbon-dark.base00;
    };
    flexoki-dark = import ../../themes/schemes/flexoki-dark.nix;
  };
in
{
  options.theme = {
    active = lib.mkOption {
      type = lib.types.enum (lib.attrNames schemes);
      default = "oxocarbon-oled";
      description = "Active base16 color scheme (key into themes/schemes/).";
    };

    colors = lib.mkOption {
      type = lib.types.attrs;
      readOnly = true;
      internal = true;
      description = "Resolved base16 palette for theme.active.";
    };
  };

  config.theme.colors = schemes.${config.theme.active};
}
