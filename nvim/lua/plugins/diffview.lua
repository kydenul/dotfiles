-- Diffview
-- 也是 neogit / gitgraph 的依赖；gho / ghc 定义在 neogit.lua

return {
  "sindrets/diffview.nvim",

  cmd = { "DiffviewOpen", "DiffviewFileHistory", "DiffviewClose" },
  keys = {
    { "ghf", "<cmd>DiffviewFileHistory %<cr>", desc = "[GitDiffview] Current file history" },
    { "ghF", "<cmd>DiffviewFileHistory<cr>", desc = "[GitDiffview] Repo history" },
  },

  opts = function()
    local close = { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close Diffview" } }
    return {
      -- 旧版本一侧的新增行显示为删除色，并弱化删除填充符
      enhanced_diff_hl = true,
      view = {
        -- 上方 OURS / BASE / THEIRS，下方整行为结果
        merge_tool = { layout = "diff3_mixed", disable_diagnostics = true },
      },
      file_panel = { win_config = { width = 40 } },
      hooks = {
        diff_buf_read = function()
          vim.opt_local.wrap = false
          vim.opt_local.list = false
        end,
      },
      keymaps = {
        view = { close },
        file_panel = { close },
        file_history_panel = { close },
      },
    }
  end,
}
