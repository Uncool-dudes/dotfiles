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

    # Without this, settings.json's enabledPlugins references to
    # gopls-lsp@claude-plugins-official / rust-analyzer-lsp@claude-plugins-official
    # dangle after a config wipe - the marketplace registration itself was only
    # ever imperative state in ~/.claude/plugins/known_marketplaces.json.
    marketplaces = {
      claude-plugins-official = inputs.claude-plugins-official;
    };

    plugins = {
      # Command-only plugin (no SKILL.md), so it cannot live in the loadout
      # library, which indexes skills.
      insecure-defaults = "${sources.trailofbits}/plugins/insecure-defaults";
    };
  };
}
