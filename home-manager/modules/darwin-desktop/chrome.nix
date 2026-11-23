{ ... }:
{
  programs.google-chrome = {
    enable = true;
    # Chrome comes from the Homebrew cask and updates itself.
    package = null;

    # Written to External Extensions/, which sits beside the profiles, so every
    # profile offers all of them: Chrome has no per-profile list Nix can write
    # (Secure Preferences is HMAC-signed). Each profile asks once to enable a
    # new one. Chrome Web Store Payments and Google Docs Offline ship with
    # Chrome and aren't listed.
    extensions = [
      { id = "aeblfdkhhhdcdjpifhhbdiojplfjncoa"; } # 1Password
      { id = "kkgmmlflilcfcogmfpnhakfamdkdcbpl"; } # AutoScroll 2.0
      { id = "egehpkpgpgooebopjihjmnpejnjafefi"; } # Better History
      { id = "fcoeoabgfenejglbffodgkkbkcdhcgfn"; } # Claude
      { id = "eimadpbcbfnmbkopoojfekhnkhdbieeh"; } # Dark Reader
      { id = "ponfpcnoihfmfllpaingbgckeeldkhle"; } # Enhancer for YouTube
      { id = "mnjggcdmjocbbbhaepdhchncahnbgone"; } # SponsorBlock
      { id = "iaiomicjabeggjcfkbimgmglanimpnae"; } # Tab Session Manager
      { id = "dhdgffkkebhmkfjojejmpbldmpobfkfo"; } # Tampermonkey
      { id = "ddkjiahejlhfcafbddmgiahcphecmpfh"; } # uBlock Origin Lite
      { id = "gfbliohnnapiefjpjlpjnehglfpaknnc"; } # Surfingkeys
      { id = "jghecgabfgfdldnmbfkhmffcabddioke"; } # Volume Master
    ];
  };

  # Surfingkeys can't be pointed at this file declaratively: once per profile,
  # set "Load settings from" to /Users/<you>/.surfingkeys.js in its settings
  # and turn on "Allow access to file URLs" in chrome://extensions.
  home.file.".surfingkeys.js".source = ./surfingkeys.js;
}
