local opts = {
  noremap = true, -- non-recursive
  silent = true, -- do not show message
}

-- Map leader key
vim.g.mapleader = " "

----------------------------------
-- Insert mode --
----------------------------------
vim.keymap.set("i", "jk", "<ESC>")

----------------------------------
-- Normal mode --
----------------------------------

-- Quick open CMD input
vim.keymap.set("n", "<leader>o", ":", { noremap = true, desc = "[CMD] Open command input" })

-- New windows
vim.keymap.set("n", "\\", "<CMD>:sp<CR>", { desc = "Split window horizontally" })
vim.keymap.set("n", "|", "<CMD>:vsp<CR>", { desc = "Split window vertically" })
vim.keymap.set("n", "<leader>wd", "<CMD>:close<CR>", { desc = "Close window" })

-- Resize with arrows
vim.keymap.set("n", "<C-Up>", ":resize +3<CR>", opts)
vim.keymap.set("n", "<C-Down>", ":resize -3<CR>", opts)
vim.keymap.set("n", "<C-Left>", ":vertical resize +3<CR>", opts)
vim.keymap.set("n", "<C-Right>", ":vertical resize -3<CR>", opts)

-- Ctrl + hjkl 在 nvim 窗口之间跳转；到边界时交给 Rex 切 pane（配套 rex/init.lua）
local rex_direction = { h = "left", j = "down", k = "up", l = "right" }

local function navigate(key)
  local win = vim.api.nvim_get_current_win()
  vim.cmd.wincmd(key)
  if vim.api.nvim_get_current_win() ~= win then
    return
  end
  -- 只在 Rex 终端内接管边界；不在 Rex 内时保持原来的 <C-w> 语义
  if vim.env.REX_BLOCK and vim.fn.executable("rex") == 1 then
    -- REX_BLOCK 让 rex focus 知道从哪个 pane 出发；异步执行，不阻塞 nvim
    vim.system({ "rex", "focus", rex_direction[key] })
  end
end

for _, key in ipairs({ "h", "j", "k", "l" }) do
  vim.keymap.set("n", "<C-" .. key .. ">", function()
    navigate(key)
  end, opts)
end

-- Save file
vim.keymap.set("n", "<leader>w", ":w!<CR>", { noremap = true, silent = true, desc = "[File] Save" }) -- Save file
-- Quick save and quit
vim.keymap.set("n", "<leader>Q", "<Cmd>qa<CR>", { noremap = true, silent = true, desc = "Quit all" })

-- Close current tab
vim.keymap.set("n", "<leader>tc", "<Cmd>tabclose<CR>", { noremap = true, silent = true, desc = "[Tab] Close current" })

-- Clear highlight
vim.keymap.set("n", "<leader>nh", ":nohl<CR>")

-- Hint: use 'H L' to move to beginning or end of line
vim.keymap.set({ "n", "v" }, "H", "^", { desc = "[Cursor] Move to start of line" })
vim.keymap.set({ "n", "v" }, "L", "$", { desc = "[Cursor] Move to end of line" })

----------------------------------
-- Visual mode --
----------------------------------
-- Hint: start visual mode with the same area as the previous area and the same mode
vim.keymap.set("v", "<", "<gv", opts)
vim.keymap.set("v", ">", ">gv", opts)

-- Up and down by visual line
vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv")
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv")

-- Visual mode, 粘贴不要复制
vim.keymap.set("v", "p", '"_dP', opts)

-- IncRename
vim.keymap.set("n", "<leader>rn", function()
  return ":IncRename " .. vim.fn.expand("<cword>")
end, { expr = true, desc = "[IncRename] Rename" })

-- Toggle nvim-tree
-- stylua: ignore
vim.keymap.set({ "n", "t" }, "<leader>e", "<Cmd>NvimTreeToggle<CR>", { noremap = true, silent = true, nowait = true, desc = "[NvimTree] Toggle" })
