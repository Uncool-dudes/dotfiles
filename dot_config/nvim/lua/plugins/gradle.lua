-- lua/plugins/gradle.lua
-- Groovy build scripts (build.gradle, settings.gradle) via Microsoft's
-- gradle-language-server; Kotlin DSL scripts (*.gradle.kts) are covered by
-- the lang.kotlin extra in lazyvim.json, since gradle_ls only handles groovy.
return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "groovy" } },
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        gradle_ls = {},
      },
    },
  },
}
