{ ... }:
{
  homebrew = {
    enable = true;

    onActivation = {
      cleanup = "uninstall";
      upgrade = false;
      autoUpdate = false;
    };

    brews = [
      "blueutil"
      # Brew over nixpkgs: `cloudflared service install` writes its own binary
      # path into a launchd plist, so keep it at a fixed /opt/homebrew path.
      "cloudflared"
      "mole"
      "rtk"
    ];

    casks = [
      "adobe-acrobat-pro"
      "gcloud-cli"
      "1password"
      "1password-cli"
      "alfred"
      "bartender"
      "bettertouchtool"
      "calibre"
      "claude"
      "cleanshot"
      # Cling (lowtechguys) has no cask and ships an unversioned DMG that
      # self-updates, so it's installed by hand from lowtechguys.com/cling.
      "clop"
      "devonthink"
      "font-geist-mono-nerd-font"
      "font-iosevka-nerd-font"
      "font-iosevka-ss08"
      "font-victor-mono-nerd-font"
      "google-chrome"
      "hazel"
      "iina"
      "jetbrains-toolbox"
      # Cask over nix-darwin's services.karabiner-elements: that module recopies
      # the driver app on every switch (re-prompting for permissions) and nixpkgs
      # lags upstream.
      "karabiner-elements"
      "little-snitch"
      "lunar"
      "megasync"
      "microsoft-auto-update"
      "microsoft-excel"
      "microsoft-powerpoint"
      "microsoft-word"
      "mochi"
      "mullvad-vpn"
      "orbstack"
      "popclip"
      "postman"
      "proxyman"
      "rcmd"
      "soulver"
      "superhuman"
      "tg-pro"
      "ti-connect-ce"
      "typora"
      "visual-studio-code"
      "yubico-authenticator"
      "zotero"
    ];

    masApps = {
      "Amphetamine" = 937984704;
      "Keka" = 470158793;
      "WhatsApp" = 310633997;
      "Gestimer 2" = 6447125648;
      "Things 3" = 904280696;
      # No cask; one App Store purchase also covers the iPhone/iPad app.
      "PastePal" = 1503446680;
    };
  };
}
