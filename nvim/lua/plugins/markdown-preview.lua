-- markdown-preview.nvim: live preview in the browser (complements render-markdown.nvim, which renders in-buffer)

return {
  "iamcco/markdown-preview.nvim",
  cmd = { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownPreviewStop" },
  ft = { "markdown" },
  build = "cd app && npm install",
  init = function()
    -- Keep the preview open when switching buffers
    vim.g.mkdp_auto_close = 0
  end,
  keys = {
    { "<leader>mp", "<cmd>MarkdownPreviewToggle<cr>", ft = "markdown", desc = "Markdown preview (browser)" },
  },
}
