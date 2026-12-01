-- markdown-preview.nvim: live preview in the browser (complements render-markdown.nvim, which renders in-buffer)

-- Kill preview servers left by other nvim instances so the fixed port is free.
-- Blocks until the port is released (SIGKILL after ~1s), otherwise the new server hits EADDRINUSE.
local function kill_stale_preview()
  local me = tostring(vim.fn.getpid())
  local function listeners()
    return vim.fn.systemlist({ "lsof", "-t", "-iTCP:" .. vim.g.mkdp_port, "-sTCP:LISTEN" })
  end
  local victims = {}
  for _, pid in ipairs(listeners()) do
    local info = vim.trim(vim.fn.system({ "ps", "-p", pid, "-o", "ppid=,args=" }))
    local ppid = info:match("^(%d+)")
    -- Only touch markdown-preview servers that don't belong to this nvim
    if ppid ~= me and info:find("markdown-preview.nvim", 1, true) then
      vim.uv.kill(tonumber(pid), "sigterm")
      table.insert(victims, tonumber(pid))
    end
  end
  if #victims == 0 then
    return
  end
  local freed = vim.wait(1000, function()
    return #listeners() == 0
  end, 50)
  if not freed then
    for _, pid in ipairs(victims) do
      vim.uv.kill(pid, "sigkill")
    end
    vim.wait(500, function()
      return #listeners() == 0
    end, 50)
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
  config = function()
    -- The plugin defines :MarkdownPreview* as buffer-local commands on BufEnter/FileType.
    -- Redefine them afterwards (our autocmd is registered later, so it runs later) so every entry
    -- point (commands and <leader>mp) cleans up stale servers first.
    local function wrap_commands()
      vim.api.nvim_buf_create_user_command(0, "MarkdownPreview", function()
        kill_stale_preview()
        vim.fn["mkdp#util#open_preview_page"]()
      end, {})
      vim.api.nvim_buf_create_user_command(0, "MarkdownPreviewToggle", function()
        kill_stale_preview()
        vim.fn["mkdp#util#toggle_preview"]()
      end, {})
    end
    vim.api.nvim_create_autocmd({ "BufEnter", "FileType" }, {
      group = vim.api.nvim_create_augroup("mkdp_kill_stale", { clear = true }),
      callback = function(args)
        if vim.fn.exists(":MarkdownPreview") == 2 and vim.bo[args.buf].filetype == "markdown" then
          wrap_commands()
        end
      end,
    })
    if vim.fn.exists(":MarkdownPreview") == 2 then
      wrap_commands()
    end
  end,
  keys = {
    {
      "<leader>mp",
      "<cmd>MarkdownPreviewToggle<cr>",
      ft = "markdown",
      desc = "Markdown preview (browser)",
    },
  },
}
