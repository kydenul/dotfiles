-- Treesitter

return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  build = ":TSUpdate",
  main = "nvim-treesitter",
  event = { "BufReadPost", "BufNewFile" },

  dependencies = {
    { "nvim-treesitter/nvim-treesitter-textobjects", branch = "main" },
    "nvim-treesitter/nvim-treesitter-context",
    "windwp/nvim-ts-autotag",
    "andymass/vim-matchup",

    -- ==============================================================
    -- Rainbow Delimiters
    -- ==============================================================
    {
      "HiPhish/rainbow-delimiters.nvim",
      event = "BufReadPost",
      submodules = false,
      config = true,
      main = "rainbow-delimiters.setup",
    },
  },

  init = function()
    local has_cli --- @type boolean|nil cached result

    vim.api.nvim_create_autocmd("FileType", {
      callback = function(args)
        local buf = args.buf
        if vim.bo[buf].buftype ~= "" then
          return
        end

        local ok, treesitter = pcall(require, "nvim-treesitter")
        if not ok then
          return
        end

        local lang = vim.treesitter.language.get_lang(vim.bo[buf].filetype)
        if not lang then
          return
        end
        if vim.treesitter.language.add(lang) then
          vim.treesitter.start(buf, lang)
          return
        end
        if not vim.list_contains(treesitter.get_available(), lang) then
          return
        end

        if has_cli == nil then
          has_cli = vim.fn.executable("tree-sitter") == 1
        end
        if not has_cli then
          vim.api.nvim_echo({
            {
              "tree-sitter CLI not found. Parsers cannot be installed.",
              "ErrorMsg",
            },
          }, true, {})
          return
        end

        treesitter.install(lang):await(function(err, installed)
          if
            not err
            and installed
            and vim.api.nvim_buf_is_loaded(buf)
            and vim.treesitter.language.get_lang(vim.bo[buf].filetype) == lang
            and vim.treesitter.language.add(lang)
          then
            vim.treesitter.start(buf, lang)
          end
        end)
      end,
    })
  end,
  opts = {
    ensure_installed = {
      "c",
      "cmake",
      "comment", -- for tags like TODO:, FIXME(user)
      "cpp",
      "css",
      "bash",
      "diff", -- git diff
      "dockerfile",
      "git_rebase",
      "gitcommit",
      "gitattributes",
      "gitignore",
      "go",
      "gomod",
      "html",
      "ini",
      "javascript",
      "json",
      "lua",
      "luadoc", -- Added for better Lua documentation support
      "make",
      "markdown",
      "markdown_inline",
      "python",
      "query", -- Added for treesitter query language
      "regex", -- Added for regex highlighting
      "rust",
      "scss", -- snacks.image inline rendering
      "sql",
      "php",
      "toml",
      "tsx", -- Added for TypeScript JSX
      "typescript",
      "vim",
      "vimdoc", -- Added for Vim help documentation
      "yaml",
      "xml",
    },
  },
  config = function(_, opts)
    -- Auto tag setup (auto close/rename HTML/JSX tags)
    require("nvim-ts-autotag").setup({
      opts = {
        enable_close = true, -- Auto close tags
        enable_rename = true, -- Auto rename pairs of tags
        enable_close_on_slash = false, -- Auto close on trailing </
      },
    })

    -- Treesitter context setup
    -- 0 表示不限制上下文窗口的高度
    require("treesitter-context").setup({ enable = true, max_lines = 8 })

    -- Textobjects configuration (new main branch API: setup + manual keymaps)
    require("nvim-treesitter-textobjects").setup({
      select = { lookahead = true },
      move = { set_jumps = true },
    })

    -- Move textobject keymaps
    local move = require("nvim-treesitter-textobjects.move")
    local function opt(desc)
      return { desc = "[Textobjects] " .. desc, noremap = true, silent = true, nowait = true }
    end
    --stylua: ignore start
    vim.keymap.set({ "n", "x", "o" }, "]f", function() move.goto_next_start("@function.outer", "textobjects") end, opt("Next Function Start"))
    vim.keymap.set({ "n", "x", "o" }, "]F", function() move.goto_next_end("@function.outer", "textobjects") end, opt("Next Function End"))
    vim.keymap.set({ "n", "x", "o" }, "[f", function() move.goto_previous_start("@function.outer", "textobjects") end, opt("Previous Function Start"))
    vim.keymap.set({ "n", "x", "o" }, "[F", function() move.goto_previous_end("@function.outer", "textobjects") end, opt("Previous Function End"))
    --stylua: ignore end

    local treesitter = require("nvim-treesitter")
    treesitter.setup(opts)
    if vim.fn.executable("tree-sitter") == 1 then
      treesitter.install(opts.ensure_installed)
    end
  end,
}
