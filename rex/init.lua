-- Rex 配置, 修改后执行 `rex config reload`。
-- 键位：Rex 默认已覆盖 cmd+1-9 / cmd+t / cmd+d / shift+cmd+d / cmd+w / cmd+backspace，这里只补差异
rex.bind("cmd+r", "client.tab.rename")        -- set_tab_title
rex.bind("cmd+z", "pane.zoom")                -- toggle_layout stack
rex.bind("cmd+h", "client.tab.previous")      -- previous_tab
rex.bind("cmd+l", "client.tab.next")          --  next_tab

-- copy mode：默认 shift+cmd+c 与其他快捷键冲突，改用 ctrl+shift+c
rex.unbind("shift+cmd+c")
rex.bind("ctrl+shift+c", "pane.copy_mode.enter")

-- Ctrl + hjkl 无缝切换 nvim 窗口与 Rex pane（配套 nvim/lua/custom/keymaps.lua）
-- Rex 的键位先于终端收到按键：nvim pane 里返回 false 把键下传，其余 pane 直接切 pane
local function is_nvim(ctx)
  if not ctx.block_id then
    return false
  end
  local proc = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
  local fg = proc and proc.foreground
  if not fg then
    return false
  end
  -- name 不总是可执行文件名（如 pi 的 name 是 node），argv0 也要看
  for _, s in ipairs({ fg.name or "", (fg.argv0 or ""):match("[^/]*$") }) do
    if s:match("^n?vim") then
      return true
    end
  end
  return false
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("ctrl+" .. key, function(ctx)
    if is_nvim(ctx) then
      return false
    end
    rex.session.focus_direction({ direction = direction })
    return true
  end)
end
