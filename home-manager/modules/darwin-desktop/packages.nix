{ pkgs, ... }:
let
  # Upstream's release DMG, not nixpkgs' qview: that one depends on the
  # Linux-only kimageformats and its install rules produce no .app on darwin.
  # Also why the cask is gone: the app is ad-hoc signed and not notarized, so
  # Gatekeeper rejects it. Nix downloads carry no quarantine flag, so it
  # launches anyway; the pinned hash is the only integrity check.
  qview = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "qview";
    version = "7.1";
    src = pkgs.fetchurl {
      url = "https://github.com/jurplel/qView/releases/download/${version}/qView-${version}.dmg";
      hash = "sha256-+jTQ5UYBuFV/ToeVJ7m7HnKKzlx8HGnPEmcAyk0LWBc=";
    };
    nativeBuildInputs = [ pkgs.undmg ];
    sourceRoot = ".";
    installPhase = ''
      mkdir -p $out/Applications
      cp -R qView.app $out/Applications/
    '';
  };
in
{
  home.packages = with pkgs; [
    # ISO-to-USB flashing; replaces the balenaetcher cask.
    caligula
    ffmpegthumbnailer
    # Per-component power (CPU/GPU/ANE watts) and temps without sudo, unlike
    # powermetrics.
    macmon
    qview
  ];

  # Prints the `defaults write` for a setting flipped in System Settings, to
  # find keys for system.defaults.CustomUserPreferences. uv tool, not nixpkgs:
  # neither it nor its py-dict-repr dependency is packaged.
  programs.uv.tool.packages = [ "prefsniff" ];
}
