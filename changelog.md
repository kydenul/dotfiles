# Changelog

> 本文件此前不存在，以下条目按各版本的 tag message 与 `git diff` 补记；v5.0 及更早版本的发布说明仍以各 tag 的 annotated message 为准。

## v5.2（2026-12-16）

> 补记：条目按 `v5.1..v5.2` 的源码 diff 补记，细节不在此复制，见对应配置文件与 `CLAUDE.md`。

### 新增

- **`rex/init.lua` / `nvim/lua/custom/keymaps.lua`**：以前 `<C-hjkl>` 只能在 nvim 窗口内跳转，到边界就停在原地，Rex pane 之间只能用 `cmd+h` / `cmd+l` 切 tab 或鼠标点选。现在 Rex 侧按前台进程 `name` + `argv0` 判定，nvim pane 的绑定返回 `false` 把键下传，其余 pane 用 `rex.session.focus_direction` 切 pane；nvim 侧 `wincmd` 后比较 `winid`，到边界且 `REX_BLOCK` 存在时异步执行 `rex focus <direction>`，不阻塞编辑。使用方在 Rex 内按 `ctrl+h/j/k/l` 即可跨 nvim 窗口与 Rex pane；不在 Rex 内（无 `REX_BLOCK`）保持原来的 `<C-w>` 语义，无需改 nvim 配置。验证方式见 `### 测试`。
- **`script/rex-nvim-open`**：以前双击 `.md` 由 Zed 打开。现在 `rex-nvim-open FILE...` 为每个文件用 `rex window new` 在 Rex 里新开 tab 运行 nvim；`rex-nvim-open install` 生成 `~/Applications/NvimRex.app` 并注册为 `net.daringfireball.markdown` 的默认应用（applet 没有 Rex 注入的 PATH，`rex` 回退到 `RexServer/Versions/Current` 下的绝对路径）。使用方需手动跑一次 `install` 才改变默认打开方式；未跑时脚本仍可直接调用。未经真实 Finder 双击验证。

### 变更

- ⚠️ **`rex/init.lua`**：以前 `ctrl+h/j/k/l` 原样下传给所有 pane 的终端（shell 中 `ctrl+h` 退格、`ctrl+l` 清屏等），现在被 Rex 全量拦截用于切 pane。受影响的是所有非 nvim pane 的终端程序；属于运行时行为变化，不会造成编译期报错或启动时加载失败。恢复旧行为：删掉 `rex/init.lua` 末尾 `for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" })` 的 4 个 `rex.bind` 后执行 `rex config reload`；nvim 侧代码可以保留（边界处仍会尝试 `rex focus`）。
- **`nvim/lua/plugins/sidekick.lua`**：Rex 内 sidekick agent 分屏占比由 `split.size = 0.55` 调为 `0.65`，agent pane 更宽；使用方在 Rex 内打开 sidekick 即可看到变化，`nvim/lua/plugins/sidekick.lua` 的配置键名未变。

### 变更（无 API 影响）

- **`zed/settings.json`**：仅把 `auto_update` 上方的注释从「nvim: autoread + FocusGained checktime」修正为「nvim: autoread 默认开启，0.13 起由文件 watcher 实时检测」，配置值未变。仅注释，无 API / 行为变更，使用方无需操作。

### 测试

- 本次验证：`rex config check`（bindings 8 / removals 0）、`rex config reload` 后 `rex keymap` 出现 4 条 `client.key.forward`、`luajit -b rex/init.lua /dev/null`、headless nvim 加载 `nvim/lua/custom/keymaps.lua` 与 4 个 `<C-hjkl>` callback 映射 / 窗口跳转检查、模拟 `client.key` 发 `ctrl+h` 从 pi pane 成功切到 nvim pane；`nvim --headless --clean` 加载配置退出码 0。
- 未经真实环境验证：没有在真实 Rex 终端里跑完整编辑会话，4 个方向在真实分屏布局下的边界行为与 `rex-nvim-open install` 的双击流程本次未复跑。

## v5.1（2026-12-14）

> 补记：从 `v5.0..v5.1` 的源码 diff 与 `v5.1` tag message 摘要补记，完整发布说明见 `git tag -n99 --list v5.1`。

### 新增

- **`nvim/lua/plugins/sidekick.lua`**：Rex 内（`REX_BLOCK` / `REX_SESSION`）sidekick agent 改为在 nvim 旁的 Rex split 中运行（`cli.mux.backend = "rex"`、`create = "split"`、`split.size = 0.55`），nvim 重启后 agent 仍存活；新增 `TCodex` 工具，snacks `input` 重新启用。
- **`nvim/lsp/gopls.lua`**：gopls 独立成文件，使用绝对路径 `~/go/bin/gopls`，含 `semanticTokens` 与 GOMODCACHE / GOROOT root 处理。

### 变更

- **`nvim/lua/plugins/lsp.lua` / `nvim/lua/plugins/conform.lua`**：移除 nvim-lspconfig 与 mason-lspconfig，服务器配置只放在 `nvim/lsp/*.lua` 并由 `vim.lsp.enable` 启用；二进制改由 mason-tool-installer（`ensure_installed`）安装。使用方需 `:Lazy sync` 才会清掉两个已删插件。
- **`nvim/lua/plugins/lsp.lua`**：`[d` / `]d` 回到 Neovim 默认映射，跳转后的 float 由 `vim.diagnostic.config({ jump = { on_jump } })` 提供，且支持 count；使用方按键不变。
- **`nvim/lua/custom/folding.lua`**：fold text 的标题颜色只取 treesitter capture，不再逐字符查 LSP semantic token，有无 LSP 时外观一致。

### 修复

- **`nvim/lua/plugins/sidekick.lua`**：修复 Rex 外（kitty / ghostty）每次加载 sidekick 都报 ``Invalid value for option `opts.cli.mux.backend` - found: `rex` - expected: `tmux | zellij` ``：该回归由本版本引入的 Rex split 造成（v5.0 无此问题）；现在 Rex 外只传 `enabled = false`，不再覆盖 backend。

### 变更（无 API 影响）

- **`nvim/lua/custom/options.lua`**：删掉只是重复 Neovim 0.13 默认值的选项（`wildmenu`、`incsearch`、`hlsearch`、`autoread` 及 `checktime` autocmd、`backup`、`lazyredraw`、`regexpengine`）；仅配置清理，无行为变更。
- **`nvim/lazy-lock.json`**：插件锁版本批量更新（conform、gitsigns、neogit、nvim-dap、nvim-tree、nvim-treesitter、nvim-ts-autotag、nvim-web-devicons、sidekick、snacks）。

### 测试

- v5.1 发布时验证：Neovim 0.13.0 下 9 个服务器（gopls、bashls、clangd、lua_ls、pylsp、ts_ls、intelephense、marksman、cmake）仅靠 `nvim/lsp/*.lua` 即可解析 `cmd` / `filetypes` / root；headless 下 Rex 内、Rex 外、仅 `REX_SESSION` 三种环境的 sidekick setup 均无通知。未验证：真实编辑会话里的 Rex split、fold text、snacks input 与 picker。
