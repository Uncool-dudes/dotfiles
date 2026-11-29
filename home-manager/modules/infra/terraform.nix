{ config, pkgs, ... }:
{
  home.packages = with pkgs; [
    terraform
    # Cost estimates from Terraform plans; the CLI is free but needs `infracost auth login` once.
    infracost
  ];

  # One provider download per version across every Terraform root, instead of one per
  # .terraform/ directory.
  home.sessionVariables.TF_PLUGIN_CACHE_DIR = "${config.xdg.cacheHome}/terraform/plugins";
  # Terraform refuses to start if the cache dir is missing.
  home.file.".cache/terraform/plugins/.keep".text = "";
}
