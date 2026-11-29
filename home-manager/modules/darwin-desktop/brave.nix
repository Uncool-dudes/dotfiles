{ ... }:
{
  programs.brave = {
    enable = true;
    # Brave comes from the Homebrew cask and updates itself.
    package = null;

    # Written to External Extensions/, which sits beside the profiles, so every
    # profile offers all of them: Brave has no per-profile list Nix can write
    # (Secure Preferences is HMAC-signed). Each profile asks once to enable a
    # new one.
    extensions = [
      { id = "aeblfdkhhhdcdjpifhhbdiojplfjncoa"; } # 1Password
      { id = "kkgmmlflilcfcogmfpnhakfamdkdcbpl"; } # AutoScroll 2.0
      { id = "egehpkpgpgooebopjihjmnpejnjafefi"; } # Better History
      { id = "dlnejlppicbjfcfcedcflplfjajinajd"; } # Bonjourr
      { id = "fcoeoabgfenejglbffodgkkbkcdhcgfn"; } # Claude
      { id = "eimadpbcbfnmbkopoojfekhnkhdbieeh"; } # Dark Reader
      { id = "ponfpcnoihfmfllpaingbgckeeldkhle"; } # Enhancer for YouTube
      { id = "mnjggcdmjocbbbhaepdhchncahnbgone"; } # SponsorBlock
      { id = "iaiomicjabeggjcfkbimgmglanimpnae"; } # Tab Session Manager
      { id = "dhdgffkkebhmkfjojejmpbldmpobfkfo"; } # Tampermonkey
      { id = "ddkjiahejlhfcafbddmgiahcphecmpfh"; } # uBlock Origin Lite
      { id = "dbepggeogbaibhgnhhndojpepiihcmeb"; } # Vimium
      { id = "jghecgabfgfdldnmbfkhmffcabddioke"; } # Volume Master
    ];
  };
}
