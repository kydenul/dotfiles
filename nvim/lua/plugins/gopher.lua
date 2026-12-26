-- NOTE: this plugin is already lazy-loaded and adds only about 1ms of load time to your config

return {
  "olexsmir/gopher.nvim",
  ft = "go",
  -- branch = "develop"
  -- Let lazy.nvim load Gopher before installing its Go tools.
  build = ":GoInstallDepsSync",

  ---@module "gopher"
  ---@type gopher.Config
  opts = {},
}
