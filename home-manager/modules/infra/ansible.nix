{ config, pkgs, ... }:
let
  data = "${config.xdg.dataHome}/ansible";
in
{
  # No home-manager module for ansible. ~/.ansible.cfg, not an XDG path via
  # $ANSIBLE_CONFIG: that variable outranks ./ansible.cfg, so a repo's own
  # config would stop applying.
  home.packages = with pkgs; [
    ansible
    ansible-lint
  ];

  home.file.".ansible.cfg".source = (pkgs.formats.ini { }).generate "ansible.cfg" {
    defaults = {
      # Galaxy roles/collections out of ~/.ansible, next to other XDG data.
      collections_path = "${data}/collections";
      roles_path = "${data}/roles";
      local_tmp = "${config.xdg.cacheHome}/ansible/tmp";
      interpreter_python = "auto_silent";
      callback_result_format = "yaml";
      retry_files_enabled = false;
      forks = 20;
    };
    # Fewer SSH round trips per task. Keys come from the 1Password agent via
    # ~/.ssh/config (ssh.nix), same as plain ssh.
    ssh_connection.pipelining = true;
    galaxy.cache_dir = "${config.xdg.cacheHome}/ansible/galaxy";
  };
}
