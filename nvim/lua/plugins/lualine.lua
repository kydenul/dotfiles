-- Status Line

return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  dependencies = {
    "nvim-tree/nvim-web-devicons",
  },

  config = function()
    require("lualine").setup({
      options = {
        icons_enabled = true,
        theme = "auto",
        component_separators = { left = "", right = "" },
        section_separators = { left = "", right = "" },
        disabled_filetypes = {
          statusline = { "alpha" },
          winbar = { "dap-repl" },
        },
        ignore_focus = { "NvimTree", "neo-tree", "Outline" },
        always_divide_middle = true,
        globalstatus = false,
        refresh = { statusline = 100, tabline = 100, winbar = 100 },
      },

      -- +-------------------------------------------------+
      -- | A | B | C                             X | Y | Z |
      -- +-------------------------------------------------+
      sections = {
        lualine_a = { "mode" },
        lualine_b = { "branch", "diff", "diagnostics" },
        lualine_c = {
          {
            "filename",

            -- Path configurations
            -- 0: Just the filename
            -- 1: Relative path
            -- 2: Absolute path
            -- 3: Absolute path, with tilde as the home directory
            -- 4: Filename and parent dir, with tilde as the home directory
            path = 1,
            file_status = true,
          },
        },

        lualine_x = {
          {
            -- showmode=false 后只保留宏录制提示
            function() return "recording @" .. vim.fn.reg_recording() end,
            cond = function() return vim.fn.reg_recording() ~= "" end,
            color = { fg = "#ff9e64" },
          },
          "encoding",
          "filetype",
          -- stylua: ignore
          { "filesize", cond = function() return vim.fn.getfsize(vim.fn.expand("%:p")) > 0  end }, -- Not empty file
        },

        lualine_y = {
          { "datetime", style = "%H:%M:%S" },
          "progress",
        },
        lualine_z = { "location" },
      },

      inactive_sections = {
        lualine_a = {},
        lualine_b = {},
        lualine_c = { "filename" },
        lualine_x = { "location" },
        lualine_y = {},
        lualine_z = {},
      },

      tabline = {}, -- Let another plugin handle the tabline
      winbar = {},
      inactive_winbar = {},
      extensions = {
        "nvim-tree",
        "toggleterm",
        "quickfix",
        "fugitive",
      },
    })
  end,
}
