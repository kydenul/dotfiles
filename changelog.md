# Changelog

> 本文件此前不存在，以下条目按各版本的 tag message 与 `git diff` 补记；v5.0 及更早版本的发布说明仍以各 tag 的 annotated message 为准。

## v6.0（2026-12-26）

> 补记：条目根据 `v5.2` 以来的提交和源码 diff 汇总。

### 新增

- **`script/rime-install`**：Rime 自定义配置纳入仓库，换机时可从固定的 rime-ice 提交 `a324536` 下载词库并重建。macOS 安装脚本检测到 Squirrel（鼠须管）时会执行安装，也可直接运行 `script/rime-install install`。首次安装前先启动 Squirrel 生成 `installation.yaml`，已有同名配置会被仓库版本覆盖。需要跨设备同步用户词典时，将 `RIME_SYNC_DIR` 指向私有目录，再运行 `script/rime-install sync`。详见 [安装脚本](script/rime-install)。

### 修复

- **`nvim/lsp/cmake.lua`**：自 v5.1 切换到原生 LSP 配置后，旧的 CMake 配置可能无法为 `CMakeLists.txt` 附加语言服务器。现在改用 Mason 安装的 `neocmakelsp`，并将 `CMakeLists.txt` 和 `.neocmake.toml` 纳入项目根目录识别。若 Mason 尚未安装新服务器，可运行 `:MasonInstall neocmakelsp`，再打开项目中的 `CMakeLists.txt` 检查 LSP 状态。详见 [LSP 配置](nvim/lsp/cmake.lua)。
- **`nvim-treesitter` / `conform.nvim`**：自 v3.1 起，Tree-sitter 按文件类型查找解析器，导致 JSX 和 TSX 缺少语法高亮。现在 `.jsx` 使用 `javascript` 解析器，`.tsx` 使用 `tsx` 解析器，两个文件类型也接入 `eslint_d` 和 `prettier` 格式化流程。详见 [Tree-sitter 配置](nvim/lua/plugins/nvim-treesitter.lua)和 [Conform 配置](nvim/lua/plugins/conform.lua)。
- **`nvim-dap-python`**：此前 Python 调试依赖 `PATH` 中的 `python3` 已安装 `debugpy`。现在由 Mason 提供 `debugpy-adapter`，待调试程序仍可使用显式指定的解释器或项目虚拟环境，并在两者都未设置时回退到 `PATH` 中的 Python。详见 [调试配置](nvim/lua/plugins/nvim-dap.lua)。
- **`gopher.nvim`**：插件安装后可能缺少 `json2go`，健康检查会报告 ``json2go not found on PATH, required for `:GoJson` ``。现在由 lazy.nvim 加载插件后执行 `:GoInstallDepsSync`，安装 `:GoJson` 所需的工具。已有安装可运行 `:Lazy build gopher.nvim` 补齐。详见 [Gopher 配置](nvim/lua/plugins/gopher.lua)。

### 变更（无 API 影响）

- **`nvim/lazy-lock.json`**：更新 lazy.nvim、sidekick.nvim、snacks.nvim 和多款 Tree-sitter 插件的锁定版本。详见 [插件锁文件](nvim/lazy-lock.json)。

### 测试

- 发布前的 Neovim 检查确认 JSX 和 TSX 能加载对应解析器并识别格式化器，Mason 中可找到 `neocmakelsp`，Python 调试会话可启动，且 Gopher 健康检查可找到 `json2go`。
- 本次发版检查覆盖安装脚本语法、变更的 Lua 文件能否解析、插件锁文件能否读取，以及 changelog 格式。Squirrel 从空环境重建和词典同步、Copilot 联网建议、Rex 实际按键和完整的交互式 Neovim 工作流本次未复跑。

### ⚠️ 破坏性变更

- ⚠️ **`windsurf.vim` → `copilot.lua`**：行内补全改用 GitHub Copilot，原 Windsurf 登录不能沿用。使用行内补全的用户升级后需运行 `:Copilot auth` 登录 GitHub，否则运行时不会收到建议。接受、切换及关闭建议的快捷键沿用原配置，Blink 补全菜单打开时会隐藏 Copilot 建议。使用 `codeium#*` 的自定义映射需改用 Copilot 对应的操作。详见 [Neovim 插件说明](CLAUDE.md#key-plugins--features)和 [补全配置](nvim/lua/plugins/blink-cmp.lua)。
- ⚠️ **`:MarkdownPreview` / `<leader>mp` → `:RenderMarkdown toggle`**：移除浏览器预览插件及 `:MarkdownPreviewToggle`、`:MarkdownPreviewStop`。旧命令在运行时报错，`<leader>mp` 不再打开预览。可改用 `:RenderMarkdown toggle` 在缓冲区内渲染，并更新自定义映射或脚本。依赖浏览器窗口或 Rex `18080` 端口转发的用户，可继续使用 v5.2 或自行配置浏览器预览插件。详见 [Markdown 插件说明](CLAUDE.md#key-plugins--features)。
- ⚠️ **`rex/init.lua`**：为避开快捷键冲突，复制模式入口由 `Shift+Cmd+C` 改为 `Ctrl+Shift+C`。沿用旧按键的用户或自动化需改用新组合键。更新配置后执行 `rex config reload`，新绑定即在运行时生效。详见 [Rex 配置](rex/init.lua)。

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
