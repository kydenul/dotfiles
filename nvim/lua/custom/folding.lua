-- folding

vim.o.foldcolumn = "0" -- '0' is not bad
vim.o.foldlevel = 99 -- Using ufo provider need a large value, feel free to decrease the value
vim.o.foldlevelstart = 99
vim.o.foldenable = true
vim.o.foldmethod = "expr"
vim.o.fillchars = [[eob: ,fold: ,foldopen:,foldsep: ,foldclose:]]
vim.o.foldexpr = "v:lua.vim.treesitter.foldexpr()"
vim.o.statuscolumn =
  '%=%l%s%#FoldColumn#%{foldlevel(v:lnum) > foldlevel(v:lnum - 1) ? (foldclosed(v:lnum) == -1 ? "" : "") : " " }%*'

-- 折叠头按 treesitter capture 着色（不再查 LSP semantic tokens），后面追加折叠行数
function _G.custom_foldtext()
  local start = vim.v.foldstart
  local line = vim.fn.getline(start):gsub("\t", string.rep(" ", vim.o.tabstop))
  local result, text, hl = {}, "", nil
  for i = 1, #line do
    local caps = vim.treesitter.get_captures(0, { start - 1, i - 1 })
    local new_hl = caps[#caps] and ("@" .. caps[#caps].capture) or nil
    if new_hl and new_hl ~= hl then
      if text ~= "" then
        table.insert(result, { text, hl })
      end
      text = ""
      hl = new_hl
    end
    text = text .. line:sub(i, i)
  end
  table.insert(result, { text, hl })
  table.insert(result, { "  ", nil })
  table.insert(result, { "󰛁 " .. (vim.v.foldend - start) .. " lines folded", "@comment" })
  return result
end

vim.opt.foldtext = "v:lua.custom_foldtext()"
