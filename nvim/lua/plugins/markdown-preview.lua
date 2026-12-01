-- markdown-preview.nvim: live preview in the browser (complements render-markdown.nvim, which renders in-buffer)

-- Kill preview servers left by other nvim instances so the fixed port is free
local function kill_stale_preview()
  local me = tostring(vim.fn.getpid())
  local pids = vim.fn.systemlist({ "lsof", "-t", "-iTCP:" .. vim.g.mkdp_port, "-sTCP:LISTEN" })
  for _, pid in ipairs(pids) do
    local info = vim.trim(vim.fn.system({ "ps", "-p", pid, "-o", "ppid=,args=" }))
    local ppid = info:match("^(%d+)")
    -- Only touch markdown-preview servers that don't belong to this nvim
    if ppid ~= me and info:find("markdown-preview.nvim", 1, true) then
      vim.uv.kill(tonumber(pid), "sigterm")
    end
  end
end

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
    {
      "<leader>mp",
      function()
        kill_stale_preview()
        vim.cmd("MarkdownPreviewToggle")
      end,
      ft = "markdown",
      desc = "Markdown preview (browser)",
    },
  },
}
