-- markdown-preview.nvim: live preview in the browser (complements render-markdown.nvim, which renders in-buffer)

return {
  "iamcco/markdown-preview.nvim",
  cmd = { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownPreviewStop" },
  ft = { "markdown" },
  build = "cd app && npm install",
  init = function()
    -- Keep the preview open when switching buffers
    vim.g.mkdp_auto_close = 0

    -- Fixed port (default is random 8080-9079) so a Rex forward can be set up once:
    --   rex -S <host> forward new -L 18080:localhost:18080
    -- Must be a string. The server only listens on 127.0.0.1.
    vim.g.mkdp_port = "18080"

    -- Echo the preview URL since the browser can't open on a headless remote
    vim.g.mkdp_echo_preview_url = 1
  end,
  keys = {
    { "<leader>mp", "<cmd>MarkdownPreviewToggle<cr>", ft = "markdown", desc = "Markdown preview (browser)" },
  },
}
