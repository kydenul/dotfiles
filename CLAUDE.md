# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Overview

This is a personal dotfiles repository for configuring development environments across macOS systems. It includes configurations for:
- Neovim (primary editor with extensive Lua-based plugin configuration)
- Zed (secondary editor with Vim mode)
- VSCode (alternative editor)
- Kitty (terminal emulator)
- Ghostty (alternative terminal emulator)
- Zsh (shell with Oh My Zsh and Powerlevel10k theme)

## Installation & Setup

### Neovim Setup
```bash
# Install Neovim (requires 0.13+; config uses vim.lsp.enable / vim.lsp.config / vim.uv)
brew install neovim

# Dependencies for plugins
# fd: snacks.nvim picker; pngpaste: img-clip.nvim (paste images into markdown);
# tree-sitter: CLI required by nvim-treesitter to install parsers
brew install fd pngpaste tree-sitter

# Create symlink
ln -s ~/.dotfiles/nvim/ ~/.config/nvim

# Plugin management
# Plugins auto-install on first launch via lazy.nvim
# Manual commands:
# :Lazy - Open plugin manager
# :Lazy sync - Install/update plugins
# :Mason - Manage LSP servers
```

### Shell & Terminal Setup
```bash
# Symlink configurations
ln -s ~/.dotfiles/.zshrc ~/.zshrc

# Kitty
ln -s ~/.dotfiles/kitty ~/.config/kitty
ln -s ~/.dotfiles/images ~/.config/images

# Ghostty
ln -s ~/.dotfiles/ghostty ~/.config/ghostty

# VSCode
ln -s ~/.dotfiles/vscode/keybindings.json ~/Library/Application\ Support/Code/User/keybindings.json
ln -s ~/.dotfiles/vscode/settings.json ~/Library/Application\ Support/Code/User/settings.json

# Zed
ln -s ~/.dotfiles/zed ~/.config/zed

# Claude skills/commands
ln -s ~/.dotfiles/agents/skills ~/.claude/skills
ln -s ~/.dotfiles/agents/commands ~/.claude/commands
# Shared checklists that skills link as ../../references/*.md (also ~/.tclaude, ~/.agents)
ln -s ~/.dotfiles/agents/references ~/.claude/references

# Pi skills/commands (prompt templates)
ln -s ~/.dotfiles/agents/skills ~/.agents/skills
ln -s ~/.dotfiles/agents/commands ~/.pi/agent/prompts

# Reload configurations
source ~/.zshrc
```

## Neovim Architecture

### Configuration Structure
```
nvim/
├── init.lua                   # Entry point - loads custom modules and klazy
├── lua/
│   ├── klazy.lua             # Lazy.nvim bootstrap and setup
│   ├── custom/               # Core configuration modules
│   │   ├── options.lua       # Vim options (clipboard, tabs, UI, search)
│   │   ├── keymaps.lua       # Custom key mappings
│   │   ├── folding.lua       # Code folding configuration
│   │   └── util.lua          # Utility functions
│   ├── plugins/              # Plugin configurations (24 files)
│   │   ├── lsp.lua          # LSP setup (mason + native vim.lsp.enable)
│   │   ├── blink-cmp.lua    # Autocompletion engine (Codeium AI via windsurf.vim)
│   │   ├── nvim-treesitter.lua
│   │   ├── gitsigns.lua     # Git integration
│   │   ├── which-key.lua    # Key binding hints
│   │   └── ...              # Other plugin configs
│   └── snippets/             # Custom snippets (init, cpp, go, javascript)
└── lsp/                      # Language-specific LSP configs
    ├── ts_ls.lua
    ├── clangd.lua
    ├── lua_ls.lua
    ├── pylsp.lua
    ├── bashls.lua
    ├── marksman.lua
    ├── intelephense.lua
    ├── gopls.lua
    └── cmake.lua
```

### Configuration Loading Order
1. `init.lua` loads in this order:
   - `custom.util` - Utility functions
   - `custom.keymaps` - Key mappings
   - `custom.folding` - Folding setup
   - `klazy` - Plugin manager (bootstraps lazy.nvim and loads all plugins from `lua/plugins/`)
   - `custom.options` - Vim options (loaded last to ensure overrides work)

2. Plugins are lazy-loaded via `lazy.nvim` with automatic bootstrapping on first run
3. LSP servers are configured with Neovim 0.13's native `vim.lsp.enable` / `vim.lsp.config` in `plugins/lsp.lua` plus per-server files under `lsp/`. Most are installed by Mason, but **gopls is not Mason-managed**: it is `go install`ed to `~/go/bin/gopls` and enabled with an absolute `cmd`

### Key Plugins & Features

**Core Functionality:**
- Plugin Manager: `lazy.nvim` (auto-bootstrapping, lockfile support)
- Colorscheme: `aura` (kydenul/aura.nvim, transparent; the only colorscheme plugin, configured in `plugins/ui.lua`)
- Session Management: `auto-session` (auto-saves workspace state)

**Code Intelligence:**
- LSP: `mason.nvim` (installs servers) + native `vim.lsp.enable` / `lsp/*.lua` (no nvim-lspconfig) (TypeScript, C++, Python, Lua, Bash, etc.; Go via `~/go/bin/gopls`)
- Completion: `blink-cmp` with LSP, snippets, path, and buffer sources; Codeium AI via `windsurf.vim`
- Snippets: `LuaSnip` with custom snippets in `lua/snippets/`
- Syntax: `nvim-treesitter` for advanced parsing
- Folding: Custom implementation in `custom/folding.lua` with Treesitter and semantic tokens
- Formatting: `conform.nvim` (async, multi-formatter support)
- Debugging: `nvim-dap` with Mason-installed adapters
- LSP logging is set to `OFF` in `plugins/lsp.lua` (was flooding a 45MB log with harmless cancel/clangd messages); re-enable with `vim.lsp.log.set_level("WARN")`

**Navigation & Search:**
- File Explorer: `nvim-tree` (sidebar file browser)
- Fuzzy Finder: `snacks.nvim` (picker, files, buffers, grep)
- Quick Jump: `flash.nvim` (smart motion)
- Outline: `aerial.nvim` (code structure sidebar)
- Breadcrumbs: `dropbar.nvim` (winbar breadcrumb navigation)
- Key Hints: `which-key.nvim` (displays available keybindings)

**Git:**
- `gitsigns.nvim` - Sign column indicators
- `neogit` - Full Git client interface

**UI Enhancements:**
- Statusline: `lualine`
- Messages & cmdline: Neovim builtin `ui2` (experimental, enabled in `custom/options.lua`; replaced noice.nvim); notifications via `snacks.nvim`

**Editing:**
- Surround: `nvim-surround` (add/delete/change surroundings)
- Autopairs: `nvim-autopairs` (auto-close brackets)
- Terminal: `toggleterm.nvim`
- AI Assistant: `sidekick.nvim`

**Markdown:**
- `render-markdown.nvim` - Live rendering in buffer

**Go Development:**
- `gopher.nvim` - Go-specific tooling (tags, tests, etc.)

### SSH/Remote Configuration
When working over SSH, the config automatically detects `$SSH_TTY` and enables OSC 52 clipboard integration for seamless copy/paste between remote and local systems. This is configured in `nvim/lua/custom/options.lua`.

## Shell Configuration (Zsh)

### Key Features
- Framework: Oh My Zsh
- Theme: Powerlevel10k
- Plugins: z, git, extract, web-search, zsh-autosuggestions, zsh-syntax-highlighting

### Custom Aliases
```bash
# Navigation & tools
la, ll, c (clear), vim -> nvim

# Translation (trans-shell)
tsbz, tsz (translate to Chinese)
tsbe, tse (translate to English)

# Kitty kittens
kicat (icat), kssh (ssh), kdiff (diff)

# SSH shortcuts
sshc (ssh DevCloud), sshk (ssh K-Claw), sshd (ssh DevCloud, plain)
```

### Environment Setup
- Go: GOPATH at `/Users/kyden/go`, bin directory in PATH
- Java: OpenJDK via Homebrew
- Rust: rustup via Homebrew
- Docker: Colima (Docker host via `~/.colima/default/docker.sock`)
- TERM set to `xterm-256color` for kitty SSH compatibility

## Kitty Configuration

### Key Settings
- Font: Maple Mono NF CN, 16pt
- Background: Custom image from `~/.config/images/` with `background_tint` (semi-transparent look; Kitty on macOS has no native blur); the image and tint change often, see `kitty/kitty.conf` for current values
- Terminal: `xterm-256color` (for SSH compatibility)
- Cursor: Block shape with trail effect (smoothed by the builtin `cursor-trail-motion-blur` custom shader, kitty ≥ 0.49)
- Tab bar: Top position with slant style
- Clickable file references: `detect_url_regex` turns `path/file.ext:line[:col]` (compiler output) into links; clicking opens nvim at that position via `kitty/open-actions.conf` → `script/open-file-ref` (opens a new kitty OS window)

### Keybindings
Native Kitty tabs/windows (`kitty/kitty.conf`):
- `Cmd+1-9` - Switch tabs 1-9
- `Cmd+T` - New tab (cwd)
- `Cmd+D` / `Cmd+Shift+D` - Split window vertically / horizontally
- `Cmd+W` - Close current window
- `Cmd+R` - Rename tab
- `Cmd+H` / `Cmd+L` - Previous / next tab
- `Cmd+Z` - Toggle stack layout (zoom)

## Ghostty Configuration

### Key Settings
- Theme: Catppuccin Mocha
- Font: Maple Mono NF CN, 16pt
- Background: Custom image — `background-image-opacity = 0.1`, window `background-opacity = 0.85`, `background-blur-radius = 36`
- Window: Hidden titlebar, saves state
- Quick Terminal: `Ctrl+Shift+`` (global hotkey, top position)

## Zed Configuration

### Key Settings
- Font: Maple Mono NF CN (primary), Hack Nerd Font Mono (fallback); buffer 18pt, UI 16pt
- Theme: Gruvbox (Dark Hard / Light, follows system mode)
- Vim mode enabled with system clipboard; leader `<Space>`
- Base keymap: VSCode
- Agent: default profile `write`, model `gemini-3.1-pro-preview` with thinking enabled, docked left
- SSH connections: DevCloud remote development support

### Features
- Relative line numbers enabled
- Cursor: bar shape, no blink
- Soft wrap at editor width, wrap guide at 120
- Outline panel on right side
- Collaboration panel: docked on the right with its button hidden (not disabled)
- Telemetry disabled

## VSCode Configuration

### Key Settings (`vscode/settings.json`)
- Theme: `OM Theme (Night Owl Italic)`; side bar on the right; minimap disabled
- Font: Maple Mono NF CN 16pt (fallbacks Hack Nerd Font Mono, Fira Code, Source Code Pro)
- VSCodeVim: leader `<Space>`, easymotion, system clipboard, highlighted yank (500ms), custom normal/insert/visual mode bindings
- Go: `golangci-lint` as both lint tool (`--fast-only`) and custom formatter (`golangci-lint fmt --stdin`, which applies the repo's `gofumpt` + `gci` config); parameter-name inlay hints off
- Claude Code extension: runs through the tclaude wrapper (`claudeCode.claudeProcessWrapper = /opt/homebrew/bin/tclaude`), opened in the panel/terminal
- GitLens: graph in the editor, details on the right, commit files as a list

### Keybindings (`vscode/keybindings.json`)
- `F12` - focus outline
- Explorer (Vim-style): `space e` toggle sidebar, `a` / `shift+a` new file / folder, `r` rename, `d` delete, `y` / `x` / `p` copy / cut / paste, `o` / `shift+o` open / open to side
- `Tab` / `Ctrl-j` / `Ctrl-k` move through suggestions, `<C-Space>` trigger, `Ctrl-e` dismiss
- `Esc` returns focus to the editor from the explorer, search, terminal, panel, and CodeBuddy chat

## tclaude-proxy (Internal Claude Gateway)

`script/tclaude-proxy` re-exports the local gateway spawned by Tencent's
`tclaude` CLI, so native `claude`, `pi` (pi-coding-agent), and cc-switch can use
the internal `copilot.tencent.com` endpoint. Auth happens inside the tclaude
daemon; the client only needs `ANTHROPIC_AUTH_TOKEN=placeholder`.
When tcodex is installed, these commands also maintain an independent tcodex
gateway and export its live catalog to Pi. See `docs/tclaude-proxy.md` §4.2.1;
implementation and regression tests are in `script/lib/tclaude-proxy/`
(`tclaude.sh`, `tcodex.py`, `cli.sh`, `agent.sh`, `logs.py`, `proxy_test.py`).

- `script/tclaude-proxy` — CLI entry: `start` / `ensure`, `agent`, `logs`,
  `status`, `port`, `url`, `env`, `doctor`, `sync-ccswitch [claude|pi] [--apply]` (no app arg = both; dry-run
  unless `--apply`)
- `tclaude-proxy agent install` — installs a launchd agent
  (`com.kyden.tclaude-proxy`) that runs `tclaude-proxy ensure` every 5 min to
  keep both installed gateways alive and refresh Pi's existing provider model
  lists from the live `/v1/models`; `script/tclaude-proxy-agent.sh` is a compatibility entry
- `.zshrc` already adds `~/.dotfiles/script` to `$PATH`

Key facts:
- Read the daemon port from `~/.tclaude/tcli/daemon/metadata.json` (`url`; tclaude
  ≥ 0.1.9 — older builds used `~/.tclaude/daemon.json`, which is left behind stale
  after an upgrade); never hardcode it.
- `X-Claude-Code-Session-Id` is mandatory upstream. Native `claude` sends it; raw
  curl / SDK calls must add it or get a misleading "Failed to reach upstream
  gateway" error. Any stable string works — it need not be a UUID.
- The two cc-switch data flows run in **opposite** directions: for `claude`,
  cc-switch *writes* `~/.claude/settings.json`; for `pi`, cc-switch *reads*
  `~/.pi/agent/models.json`. So wiring pi up means writing that file.
- pi's Anthropic SDK sends `x-api-key`, which the gateway rejects with
  `401 invalid_format`. The generated provider sets `"x-api-key": ""` to suppress
  it — do not "clean up" that line. `doctor` check 7 verifies it.
- `sync-ccswitch claude --apply` also fixes the stale port stored in cc-switch's DB:
  it backs the DB up to `~/.cc-switch/backups/`, quits CC Switch, rewrites only
  `env.ANTHROPIC_BASE_URL` of local-proxy providers, then relaunches it if it was
  running. Port drift is the usual reason to run it.
- A 401 upstream forces a logout (`tclaude login` to recover) — the launchd agent
  can't fix that; `doctor` distinguishes it from a crashed daemon.
- `sync-ccswitch pi` skips the two `[1m]` ids that upstream rejects with a 400
  (`claude-sonnet-5-5[1m]`, `claude-opus-5-5[1m]`, listed in `PI_EXCLUDE_MODELS`);
  the bare `claude-sonnet-5-5` / `claude-opus-5-5` ids (from `PI_EXTRA_MODELS`) are
  the working 1M variants. Only `claude-hy4*` (incl. `claude-hy4flash`), `claude-kimi-k3` and
  `claude-echo` need `allowEmptySignature=true`; glm/deepseek/claude models sign
  normally. tclaude 0.1.11 removed `claude-haiku-4-5`, `claude-glm-5.2` and
  `claude-hy3` upstream (400 `11102`), so the haiku tier is now `claude-haiku-5-5`.
- When probing the gateway by hand, send only `Authorization` + `X-Claude-Code-Session-Id`.
  Adding `x-api-key` yields a misleading `401 "session has expired"` even though you
  are still logged in.
- Full write-up: `docs/tclaude-proxy.md` (Chinese).

## Rex Remote Tunnel

`script/rex-tunnel-agent.sh` (`install` / `uninstall` / `status` / `logs`) installs a
launchd agent (`com.kyden.rex-tunnel.<host>`) that runs `ssh -N -L` to forward a
remote Rex server's Unix socket to `~/.ssh/rex-<host>.sock`; in Rex for Mac,
**Add Remote Host…** with that path. Defaults to the `DevCloud` ssh alias; override
with `REX_TUNNEL_HOST` / `REX_TUNNEL_REMOTE_SOCK` at install time.

- Used because iOA blocks Tailscale. Forwarding the socket (not a TCP listener) means
  no `--allow-anonymous`: Rex sees the caller as `uid 0 over unix`. Needs a Rex for
  Mac / CLI build from 2026-10-29 or later (Unix socket hosts).
- Remote side (DevCloud, TencentOS 4, root): Rex installed from the RPM repo
  (`/etc/yum.repos.d/rex.repo`, `preview` channel — `install.sh` doesn't recognise
  TencentOS), run as a systemd **user** unit `~/.config/systemd/user/rex.service`
  (`rex server run --listen %t/rex/server.sock`) with `loginctl enable-linger root`
  so `/run/user/0` survives logout.
- Install requires passwordless (`BatchMode`) ssh; a dead link is redialed within ~45s.
- Both ends auto-start (Linux at boot via linger, Mac at login via launchd). Cases that
  still need a hand: `rex server stop` isn't restarted (`Restart=on-failure`) — run
  `systemctl --user start rex`; any `rex` command while it's down autostarts a stray
  server outside systemd on the same socket — `rex server stop` it first; `dnf upgrade`
  doesn't restart the user unit — `systemctl --user restart rex` (kills running programs).
- Full write-up and troubleshooting: `docs/rex-remote.md` (Chinese).

## Working with This Repository

### Making Configuration Changes

**Neovim Plugins:**
- New plugins go in `nvim/lua/plugins/` as individual files
- Each plugin file should return a lazy.nvim spec table
- Use `require('lazy').setup({ { import = 'plugins' } })` pattern
- LSP-specific configs go in `nvim/lsp/<server>.lua`

**Custom Options/Keymaps:**
- Edit `nvim/lua/custom/options.lua` for Vim settings
- Edit `nvim/lua/custom/keymaps.lua` for key mappings
- Changes take effect after restarting Neovim or `:source %`

**Shell Configuration:**
- Zsh: Edit `.zshrc` (sourced on new shells)
- Kitty: Edit `kitty/kitty.conf` (reload with `Ctrl+Shift+F5` or restart)
- Ghostty: Edit `ghostty/config` (auto-reloads on save)
- Zed: Edit `zed/settings.json` and `zed/keymap.json` (auto-reloads on save)

**Agent Skills (`agents/skills/`):**
- Sources: most skills and `agents/references/` are hand-copied from addyosmani/agent-skills (`skills/`, `references/`; last synced at `301b02b`, 2026-11-01); `drawio` from jgraph/drawio-mcp `plugins/claude-code/skills/drawio`; `tencent-ppt` is internal, no public upstream
- mattpocock/skills is a git submodule at `agents/vendor/mattpocock-skills` (pinned SHA); each adopted skill is a committed relative symlink in `agents/skills/` (e.g. `tdd -> ../vendor/mattpocock-skills/skills/engineering/tdd`). It replaced the local `test-driven-development`, `debugging-and-error-recovery`, `brainstorming`, `planning-and-task-breakdown`, `incremental-implementation` and `code-review-and-quality`; the other adopted skills (`pr`, `domain-modeling`, `codebase-design`, `improve-codebase-architecture`, `prototype`, `research`, `writing-for-agents`, `to-spec`, `wayfinder`, `implement-spec`, `grill-*`) sit next to local skills that overlap only partly. Upgrade: `git submodule update --remote agents/vendor/mattpocock-skills`, review `git diff`, commit the new SHA; to adopt another skill add one `ln -s` (skills reference each other by name, so adopt dependencies too). Fresh clones need `git submodule update --init` (the installers do it). Upstream engineering skills need `/setup-matt-pocock-skills` once per repo
- When re-syncing from addyosmani/agent-skills: skip `interview-me`, `idea-refine`, `spec-driven-development`, `test-driven-development`, `debugging-and-error-recovery`, `planning-and-task-breakdown`, `incremental-implementation`, `code-review-and-quality` (superseded by mattpocock skills), and keep the local edit to `using-agent-skills` that routes to the mattpocock skill names
- Skills link `../../references/*.md` relative to the symlinked skills dir, so `~/.claude`, `~/.tclaude` and `~/.agents` each need a `references` link to `agents/references` (the installers create them)
- The `agent-skills@addy-agent-skills` plugin and its marketplace are uninstalled from both `~/.tclaude` and `~/.claude`: it duplicated every skill here with an older copy (and brought the removed ones back as `agent-skills:*`); don't reinstall it. `/agent-skills:plan` → use `/to-tickets`

### Testing Changes
```bash
# Neovim
nvim --version  # Check version (requires 0.13+)
nvim -c "checkhealth"  # Check plugin health
nvim -c "Lazy health"  # Check lazy.nvim health

# Shell
zsh -n ~/.zshrc  # Check syntax without executing
```

### Language Support

The configuration includes LSP support for:
- **Go:** gopls (with gopher.nvim for Go-specific features)
- **TypeScript/JavaScript:** ts_ls
- **C/C++:** clangd
- **Python:** pylsp
- **Lua:** lua_ls (with Neovim-specific settings)
- **Bash:** bashls
- **Markdown:** marksman
- **PHP:** intelephense
- **CMake:** cmake language server

Each language has a dedicated LSP config file in `nvim/lsp/` that can be customized independently.

## Important Notes

- **Leader key:** `<Space>` in Neovim
- **Colorscheme:** `aura` (kydenul/aura.nvim); set at the end of `nvim/lua/custom/options.lua`
- **Clipboard:** Uses OSC 52 automatically over SSH, native clipboard otherwise
- **Plugin lockfile:** `nvim/lazy-lock.json` pins plugin versions for reproducibility
- **Git commit template:** `.gitmessage` provides structured commit format
- **Markdown linting:** the install scripts still attempt to symlink `~/.dotfiles/.markdownlint.json`, but this repo does not ship that file, so `safe_link` skips it with a warning
- **Terminal fonts:** Maple Mono NF CN is the primary font across Kitty, Ghostty, and Zed (16pt in Kitty/Ghostty; 18pt buffer in Zed)

## Documentation

- `docs/tclaude-proxy.md` — internal Claude gateway proxy: daemon contract, cc-switch/pi wiring, troubleshooting (Chinese)
- `docs/rex-remote.md` — Rex for Mac → DevCloud over an SSH-forwarded Unix socket: remote install on TencentOS, auto-start, failure cases (Chinese)
- `docs/local-llama-cpp.md` — running local GGUF models with `llama-server` and wiring them into Pi
- `docs/pi-resource-config.md` — enabling/disabling Pi packages, extensions, skills, prompts via `pi config` (Chinese)
