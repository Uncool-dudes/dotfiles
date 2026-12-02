{ config, pkgs, ... }: {
  programs.uv = {
    enable = true;
    python = {
      versions = [
        "3.13"
        "3.12"
      ];
      default = "3.13";
    };
    tool.packages = [
      "black"
      "sqlfluff"
    ];
  };

  # The JVM language servers Neovim uses for Gradle and Kotlin need a runtime;
  # macOS's /usr/bin/java is only a stub. Also sets JAVA_HOME.
  programs.java = {
    enable = true;
    package = pkgs.jdk21;
  };

  programs.go = {
    enable = true;
    telemetry.mode = "off";
    env = {
      GOBIN = "${config.home.homeDirectory}/go/bin";
      GOPRIVATE = [
        "github.com/apaag-solutions-lab"
        "github.com/fabrikiot"
        "github.com/ratchio"
      ];
      GOCACHE = "${config.xdg.cacheHome}/go-build";
      GOMODCACHE = "${config.xdg.cacheHome}/go-mod";
      # Without it the package dir is part of the build cache key, so every
      # git worktree of a repo compiles into its own copy of the cache.
      GOFLAGS = "-trimpath";
    };
  };

  programs.pnpm = {
    enable = true;
    pnpmHome = "${config.home.homeDirectory}/.pnpm-global";
  };

  launchd.agents.go-clean-cache = {
    enable = true;
    config = {
      ProgramArguments = [
        "/etc/profiles/per-user/${config.home.username}/bin/go"
        "clean"
        "-cache"
      ];
      StartCalendarInterval = [
        {
          Day = 1;
          Hour = 4;
          Minute = 0;
        }
      ];
      RunAtLoad = false;
      StandardOutPath = "/tmp/go-clean-cache.log";
      StandardErrorPath = "/tmp/go-clean-cache.err";
    };
  };

  # sccache keys compiled crates by their inputs, so each worktree of a Rust repo reuses
  # dependencies another one already built instead of compiling them again.
  home.sessionVariables = {
    RUSTC_WRAPPER = "${pkgs.sccache}/bin/sccache";
    SCCACHE_DIR = "${config.xdg.cacheHome}/sccache";
    SCCACHE_CACHE_SIZE = "30G";
  };

  # Full debuginfo makes a Tauri app's dev target/ about 4.5G per worktree. Line tables
  # still give file:line in panics and backtraces for workspace crates; dependencies
  # get none, since stepping into them is rare. A repo's own [profile.dev] wins.
  # Incremental off: its session caches get rewritten on every clippy/test run (GBs of
  # disk writes per agent loop, and heat), and sccache can't cache incremental crates.
  # Costs ~0.3-0.5s per small-crate rebuild. CARGO_INCREMENTAL=1 re-enables it per shell.
  home.file.".cargo/config.toml".source = (pkgs.formats.toml { }).generate "cargo-config.toml" {
    profile.dev = {
      debug = "line-tables-only";
      incremental = false;
      package."*".debug = false;
    };
  };

  # Read-only on purpose: `rustup default`/`set`/`override` then fail loudly instead of
  # drifting from this file. Pin per-repo versions with rust-toolchain.toml. The minimal
  # profile skips rust-docs (~900M per toolchain); repos list the components they need.
  home.file.".rustup/settings.toml".source = (pkgs.formats.toml { }).generate "rustup-settings.toml" {
    version = "12";
    default_toolchain = "1.100";
    profile = "minimal";
  };

  home.sessionPath = [
    "$HOME/go/bin"
    "$HOME/.cargo/bin"
    "$HOME/.local/bin"
  ];

  home.packages = with pkgs; [
    fnm
    golangci-lint
    # Backs both the gopls-lsp Claude plugin and loadout's `go` profile MCP server.
    gopls
    delve
    govulncheck
    go-migrate
    # Its checks need postgresql-test-hook, which nixpkgs marks broken on darwin.
    (tern.overrideAttrs {
      doCheck = false;
      nativeCheckInputs = [ ];
    })
    # Flags migrations that take heavy locks or rewrite tables.
    squawk
    rustup
    # rustup's rust-analyzer proxy exits 1 under the minimal profile, which
    # breaks the rust-analyzer-lsp Claude plugin. hiPrio wins the bin/ collision.
    (lib.hiPrio rust-analyzer)
    # Servers for the vtsls / svelte-lsp Claude plugins (claude.nix).
    vtsls
    svelte-language-server
    sccache
    # nixpkgs' Rust hook forbids vendored libgit2, and convco's git2 wants the
    # SHA-256 build, which plain libgit2 lacks. Drop once nixpkgs adds it.
    (convco.overrideAttrs (o: {
      buildInputs = o.buildInputs ++ [ (libgit2.override { withExperimentalSha256 = true; }) ];
    }))
    git-absorb
    git-branchless
    # grepdiff/filterdiff pick hunks out of a diff by pattern or number, piped to
    # `git apply --cached` for staging without `add -p`.
    patchutils
    mergiraf
    lefthook
    ghq
    ast-grep
    shellcheck
    just
    tilt
    procs
    sd
    watchexec
    xh
    hyperfine
    rsync
    weaver
    spicedb
    spicedb-zed
  ];
}
