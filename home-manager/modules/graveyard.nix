# Packages considered and explicitly dropped. Not imported anywhere -
# this file is a record, not a module. Re-add to the relevant role file
# if one of these becomes useful again.
#
# grex       - regex generator from examples, zero usage
# csvlens    - CSV pager, zero usage
# gitlogue   - unclear what it does / never used
# hadolint   - Dockerfile linter, zero usage
# act        - forgot what it did, zero usage
# oha        - load-test tool, zero usage
# whosthere  - zero usage
# tig        - git TUI, redundant with lazygit
# miller     - zero usage
# onefetch   - zero usage
# croc       - file transfer, zero usage
# graphviz   - dot, zero usage
# hurl       - scripted HTTP test files (.hurl), none in use
# jujutsu    - zero usage
# virtualenv - redundant, programs.uv already manages python venvs
# topgrade   - brew upgrade already runs on darwin switch; removed as unused tool
# alloydb-auth-proxy - needs direct GCP VPC/IAM access, use ssh tunnel via dev-api.ratch.ai instead
# difftastic   - no real multi-hue syntax highlighting, only bold/dim/red/green;
#                tried as git diff.external + difftool + lazygit diffRenderer, reverted to delta
# toolong      - no config/theme support at all (confirmed via --help + README),
#                replaced hl-log-viewer with it, looked bad with default styling, ditched
# ov           - themed as $PAGER replacement for less, but its real advantages
#                (column mode, multi-highlight) are already owned by mlr/lnav/fx/jq;
#                for plain man/diff paging it added complexity with no functional win.
#                swapped to moor (walles/moor, formerly "moar") instead
# age, sops    - never wired up; every secret goes through chezmoi's
#                onepasswordRead. Bring back with sops-nix if secrets ever
#                need to live in the Nix config
# kitty        - redundant with ghostty; config was modules/darwin-desktop/kitty.nix
#                (git history has it)
# nvd          - nh already prints package diffs on switch
# balenaetcher - replaced by caligula (TUI ISO flasher)
# renamer      - Finder batch rename / vidir cover it
# adobe-creative-cloud - only Acrobat was needed; adobe-acrobat-pro cask instead
# paste        - subscription, barely used; BTT's clipboard manager (already
#                licensed) covers history. Hotkeys lived in paste.nix
# EdgeView 3   - Mac App Store stopgap while qview was gone; qview is back,
#                packaged from upstream's DMG in darwin-desktop/packages.nix
# MCP_DOCKER   - docker mcp gateway was a Docker Desktop plugin; dropped
#                with the switch to OrbStack
# cleanshot    - macOS native screenshots (Cmd+Shift+3/4/5, markup, recording)
#                cover it; native saves to ~/screenshots so Clop still compresses
# lunar        - macOS handles brightness natively; no external display needing DDC
# amphetamine  - `caffeinate -dimsu`; its Alfred workflow (Amphetamine Dose) went too
# gestimer     - Siri / Spotlight timers and Reminders with a time
# google-chrome - Brave instead: self-hostable, E2E-encrypted sync (go-sync)
# bartender    - no notch on this Mac; Tahoe menu bar settings hide items.
#                License restore lived in licenses.nix (git history)
# alcove       - notch Dynamic Island; this Mac's PROLED display has a native one
# vorssaint    - menu bar keep-awake / system monitor / volume mixer; didn't hold up
# mysides      - Finder sidebar favorites; nixpkgs ships a 2017 x86_64-only
#                build (needs Rosetta, being deprecated). Sidebar set by hand
#                in Finder Settings; config was darwin-desktop/finder-sidebar.nix
# surfingkeys  - Vimium instead; old config only remapped keys to Vimium's
{ }
