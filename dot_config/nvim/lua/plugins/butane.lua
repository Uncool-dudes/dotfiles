-- lua/plugins/butane.lua
-- Butane (Fedora CoreOS) configs are YAML saved as *.bu, which Neovim doesn't
-- recognise. Mapping them to yaml is enough: yamlls (lang.yaml extra) picks up
-- SchemaStore's "Butane Config" schema, which already matches *.bu.
vim.filetype.add({ extension = { bu = "yaml" } })

return {}
