{ inputs, pkgs, ... }:
let
  sources = import ./skill-sources.nix { inherit pkgs; };
in
{
  programs.claude-code = {
    enable = true;
    mutableSettings = true;
    # nixpkgs' claude-code lags upstream releases by several patch versions;
    # llm-agents.nix rebuilds daily against the actual latest release.
    package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code;

    # context/rulesDir/commandsDir/settings/mcpServers moved to chezmoi
    # (~/.claude/CLAUDE.md, rules/, commands/, settings.json,
    # skills/hm-mcp/) - mutable runtime config, not reproducible-build
    # material. ccstatusline itself stays a nix package, on PATH, so
    # chezmoi's settings.json can reference it by bare command name.
    #
    # Skills are not declared here: loadout owns them, from the library built
    # in skill-library.nix.

    # Registered so /plugin can browse and install from it; the plugins below
    # are installed from the same pinned input.
    marketplaces = {
      claude-plugins-official = inputs.claude-plugins-official;
    };

    plugins = {
      # LSP plugins give the main session and subagents the built-in LSP tool.
      # Declared here because enabledPlugins alone never installs them.
      gopls-lsp = "${inputs.claude-plugins-official}/plugins/gopls-lsp";
      rust-analyzer-lsp = "${inputs.claude-plugins-official}/plugins/rust-analyzer-lsp";
      vtsls = "${inputs.claude-code-lsps}/vtsls";
      svelte-lsp = "${inputs.claude-code-lsps}/svelte";

      # Command-only plugin (no SKILL.md), so it cannot live in the loadout
      # library, which indexes skills.
      insecure-defaults = "${sources.trailofbits}/plugins/insecure-defaults";
    };
  };
}
