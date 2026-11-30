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
      # Tauri's iOS builds install their Swift dependencies with it.
      "cocoapods"
      # Brew over nixpkgs: `cloudflared service install` writes its own binary
      # path into a launchd plist, so keep it at a fixed /opt/homebrew path.
      "cloudflared"
      "mole"
    ];

    casks = [
      "adobe-acrobat-pro"
      "gcloud-cli"
      "1password"
      "1password-cli"
      "alfred"
      "bettertouchtool"
      "brave-browser"
      "calibre"
      "claude"
      "clop"
      "devonthink"
      "font-geist-mono-nerd-font"
      "font-iosevka-nerd-font"
      "font-iosevka-ss08"
      "font-victor-mono-nerd-font"
      "forklift"
      # The cask also links the `but` CLI, used for hunk-level commit splitting.
      "gitbutler"
      "hazel"
      "iina"
      "jetbrains-toolbox"
      # Cask over nix-darwin's services.karabiner-elements: that module recopies
      # the driver app on every switch (re-prompting for permissions) and nixpkgs
      # lags upstream.
      "karabiner-elements"
      "little-snitch"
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
      "swift-quit"
      "tg-pro"
      "thelowtechguys-cling"
      "ti-connect-ce"
      "trex"
      "typora"
      "visual-studio-code"
      "yubico-authenticator"
      "zotero"
    ];

    masApps = {
      "1Password for Safari" = 1569813296;
      "Keka" = 470158793;
      "WhatsApp" = 310633997;
      # Full Xcode, not just the Command Line Tools: the iOS SDK and simulator, for Tauri mobile builds.
      "Xcode" = 497799835;
      # Paid: buy once in the App Store; mas can only install apps already owned.
      "SponsorBlock for Safari" = 1573461917;
      "uBlock Origin Lite" = 6745342698;
      "Vimari" = 1480933944;
      "Things 3" = 904280696;
      # No cask; one App Store purchase also covers the iPhone/iPad app.
      "PastePal" = 1503446680;
    };
  };
}
