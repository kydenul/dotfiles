# 复用 tclaude / tcodex 网关给原生 Claude Code 与 pi

把 `tclaude` 的本地网关代理出来，供原生 `claude` / `pi` / cc-switch 使用；
安装了 `tcodex` 时，同一套脚本也维护它的本地网关，Pi 可选择两个 provider。

> ⚠️ **先读这个**：本方案把公司内部 AI 额度（`copilot.tencent.com`，iOA SSO 鉴权、按 credits 计费）
> 转给通用客户端使用。`product.json` 里 `telemetry.report.standard.enabled: true`，用量是上报的。
> 技术上完全可行且已验证，但**是否符合内部使用政策请自行确认**。

---

## 1. 原理

`tclaude` 不是独立产品，而是 **官方 Claude Code + 一层壳**：

```
/opt/homebrew/lib/node_modules/@tencent/tclaude/
├── package.json     → 依赖 "@anthropic-ai/claude-code": "2.1.154"
├── product.json     → 覆写端点 / 模型 / 鉴权方式
└── dist/tclaude.js  → 壳逻辑（4MB webpack bundle）
```

`product.json` 声明了上游：

```json
{
  "endpoint": "https://copilot.tencent.com",
  "authentication": {
    "attributes": {
      "usernameHeader": "X-User-Id",
      "tokenHeader": "Authorization",
      "tokenType": "bearerToken",
      "prefixPath": "/plugin"
    }
  }
}
```

真正的机制在 bundle 里的 `GatewayProxyServerImpl` 与 `EnvPreparerInterceptor`。
后者反混淆后的核心是三行：

```js
en.env.ANTHROPIC_BASE_URL = ec.url; // http://127.0.0.1:<port>
en.env.ANTHROPIC_AUTH_TOKEN = "placeholder"; // 占位符，真 token 由 daemon 注入
en.env.CLAUDE_CONFIG_DIR = es; // ~/.tclaude
```

启动流程：

```
tclaude
  │
  ├─ 1. daemonManager.ensureRunning()
  │      └─ spawn: node tclaude __tclaude_daemon   (detached, unref)
  │            env: TCLAUDE_DAEMON_PORT=<port>
  │            └─ GatewayProxyServer.listen(port, "127.0.0.1")
  │
  └─ 2. 拉起真正的 claude-code，注入上面三个环境变量
           │
           ▼
     claude-code ──HTTP(Anthropic 协议)──▶ 127.0.0.1:<port>
                                              │
                                              │ 注入 Authorization: Bearer <真 token>
                                              │       X-User-Id: <uid>
                                              ▼
                                    https://copilot.tencent.com/plugin
```

**关键点：`ANTHROPIC_AUTH_TOKEN` 的值就是字符串 `"placeholder"`。**
鉴权完全在 daemon 内部完成，客户端不需要任何凭证——这是代理可被复用的根本原因。

## 2. Daemon 契约

从 bundle 中提取的常量（模块 `50092`）：

| 项           | 值                                                                 |
| ------------ | ------------------------------------------------------------------ |
| 内部启动参数 | `__tclaude_daemon`                                                 |
| 端口环境变量 | `TCLAUDE_DAEMON_PORT`（**必需**，缺失则 daemon 抛错退出）          |
| 健康检查     | `GET /__tclaude/health` → `{"ok":true,"pid":N,"version":"x"}`      |
| 停止         | `POST /__tclaude/stop`                                             |
| 元数据       | `~/.tclaude/tcli/daemon/metadata.json`（pid / port / url / version / startedAt） |
| 端口缓存     | `~/.tclaude/tcli/daemon/port`                                      |
| 启动锁       | `~/.tclaude/tcli/locks/daemon.lock`                                |

> **0.1.9 搬了家。** 0.1.8 及以前是 `~/.tclaude/daemon.json` / `daemon.port` /
> `locks/`，0.1.9 起整体挪到 `~/.tclaude/tcli/` 下（运行时也从 `runtime/` 变成
> `tcli/runtime/claude-code-<ver>/`）。**升级不会清理旧文件**，`daemon.json` 会永远停在
> 0.1.8 的 pid / version，所以脚本优先读新路径，只有新路径不存在时才回退旧路径
> （`daemon_meta_file`）。

端口分配逻辑（`acquirePort`）：

```js
let en = await this.metadataStore.readPort(); // 先读 daemon.port
if (en)
  try {
    return await this.probePort(en);
  } catch (en) {}
let ei = await this.probePort(0); // 失败则让 OS 随机分配
await this.metadataStore.writePort(ei); // 并写回 daemon.port
```

所以端口是**尽力保持稳定，但不保证**。实测已经漂过一次：`51247` → `54380`
（cc-switch 里存的 provider 还留在旧端口，`claude` 直接连不上）。
**脚本必须动态读取 daemon 元数据（`tcli/daemon/metadata.json`），不要硬编码端口。**

## 3. 验证记录

`/v1/models`（本地 handler，无需鉴权即可读）在 0.1.11 报 19 个模型，
**`claude-opus-5-5[1m]` 与 `claude-sonnet-5-5[1m]` 上游 400**
（2026-11-21、tclaude 0.1.11 复测结论不变；此前的 `claude-opus-5[1m]` 已被上游
provision，现已可用）。0.1.9、0.1.10 的清单与 0.1.8 完全一致；**0.1.11 起清单有变**：
上游下线了 `claude-haiku-4-5`、`claude-glm-5.2`、`claude-hy3`（直接请求回
`400 11102 service info not found`），新增了 `claude-hy4flash`。haiku 档位改用
`claude-haiku-5-5`（脚本里的探测模型和 cc-switch 示例已同步）。
所有 `[1m]` 模型去掉后缀也都返回 200，唯一不通的就是上面这两个 5.5 变体：

```
{"code":11102,"error":"11102:model [claude-opus-5.5-1m] service info not found"}
{"code":11102,"error":"11102:model [claude-sonnet-5.5-1m] service info not found"}
```

网关侧只挂了名字没配服务（加 `anthropic-beta: context-1m-2025-08-07`
或伪装 `claude-cli` UA 都无效）。属网关侧问题，等其修复即可，
本脚本把这两个 id 列在 `PI_EXCLUDE_MODELS` 里，不写进 pi 的模型清单（否则就是选了
必 400 的死条目）；上游 provision 好之后把它们从该列表删掉即可
（opus-5 就是这样从"挂名"变成可用的）。

**但挂掉的只有 `[1m]` 这个变体，5.5 本身是通的。** daemon 把客户端的 `[1m]`
翻译成上游的 `-1m` 后缀，而 `claude-sonnet-5.5-1m` / `claude-opus-5.5-1m` 这两项
在 APISIX 里没注册；不带后缀的 `claude-sonnet-5-5` / `claude-opus-5-5` 正常返回 200
（上游回的模型名是 `claude-sonnet-5.5` / `claude-opus-5.5`）。

去掉后缀**不损失上下文**——上游对不带后缀的模型名同样按 1M 卡。实测
（2026-10-13，sonnet 与 opus 结果一致）：

```
665690 input tokens   → 200 OK
1024061 input tokens  → 400 {"code":"context_length_exceeded","internal_code":"11115",
                             "message":"prompt is too long: 1024061 tokens > 1000000 maximum"}
```

客户端侧也一致。原生 claude 2.1.295 的模型表里 `claude-sonnet-5-5` 是
`context:{window:1e6,native_1m:!0,supports_1m_beta:!0}`、`max_output_tokens` 128000，
且两个 id 在代码里映射到同一个模型对象：

```js
if(e==="claude-sonnet-5-5"||e==="claude-sonnet-5-5[1m]")return Ag;
```

所以去掉后缀后客户端**不会**按 200K 提前触发 auto-compact。端到端验证：

```bash
ANTHROPIC_MODEL=claude-sonnet-5-5 claude -p "..."   # → NATIVE_SONNET55_OK
ANTHROPIC_MODEL=claude-opus-5-5   claude -p "..."   # → NATIVE_OPUS55_OK
```

因此本脚本给 pi 写的模型清单里，5.5 只有不带后缀的 `claude-sonnet-5-5` /
`claude-opus-5-5`（1M，见 `PI_EXTRA_MODELS`），`[1m]` 变体由 `PI_EXCLUDE_MODELS` 排除。

另外 thinking 签名会随版本变：2026-10-19（0.1.9）`claude-glm-5.2` 回过**空 `signature`**，
当时在 `PI_MODEL_META` 里给它单独加了一行 `allowEmptySignature=true`；2026-10-30（0.1.10，
连测 3 轮）它又变回真实签名，该行已删除；0.1.11 起 `claude-glm-5.2` 已被上游下线。
目前只有 `claude-hy4` / `claude-hy4flash`（2026-11-21 实测同为空签名，由 `claude-hy4` 前缀行覆盖）/
`claude-kimi-k3` / `claude-echo` 是空签名（2026-11-08 复测正式版 `claude-hy4[1m]`，仍是空签名）。
若某个 glm 再翻回空签名，在 `claude-glm-` 行上方补一条更长前缀的行即可
（最长前缀优先）。

> **探测时别同时发 `x-api-key`。** 手写 curl 探测只带 `Authorization: Bearer placeholder`
> 和 `X-Claude-Code-Session-Id`；加上 `x-api-key` 会得到 `401 "Your session has expired"`，
> 看起来像被登出，其实是请求头毒化（见上文），`tclaude-proxy doctor` 仍然是绿的。

`/v1/messages` 首次请求失败，daemon 日志给出确切原因：

```
[Error] [tclaude] X-Claude-Code-Session-Id is required
        [GatewayProxyServer] forward failed for POST /v1/messages
```

补上该 header 后成功返回 SSE 流：

```bash
curl -s -X POST http://127.0.0.1:51247/v1/messages \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer placeholder" \
  -H "anthropic-version: 2023-06-01" \
  -H "X-Claude-Code-Session-Id: 11111111-2222-3333-4444-555555555555" \
  -d '{"model":"claude-haiku-5-5","max_tokens":32,
       "messages":[{"role":"user","content":"Reply with exactly: PROXY_OK"}]}'
# → event: content_block_delta  {"text":"PROXY_OK",...}
```

原生 `claude` 二进制（2.1.235）本身就带 `X-Claude-Code-Session-Id`（grep 命中 5 处），
因此**零改造兼容**。端到端验证：

```bash
ANTHROPIC_BASE_URL=$(tclaude-proxy url) \
ANTHROPIC_AUTH_TOKEN=placeholder \
ANTHROPIC_MODEL=claude-haiku-5-5 \
CLAUDE_CONFIG_DIR=/tmp/cc-proxy-test-1 \
claude -p "Reply with exactly: NATIVE_CLAUDE_VIA_TCLAUDE_OK"
# → NATIVE_CLAUDE_VIA_TCLAUDE_OK
```

`pi` 则需要改一个请求头才能通（见 §4.3）。配好之后同样端到端验证过：

```bash
pi -p --no-session --provider tclaude --model 'claude-sonnet-5[1m]' \
   "Reply with exactly: PI_VIA_TCLAUDE_OK"
# → PI_VIA_TCLAUDE_OK

# 工具调用（真实 agent 负载，不只是文本补全）
pi -p --no-session -t read --provider tclaude --model claude-haiku-5-5 \
   "Use the read tool on /tmp/probe.txt and reply with only its contents."
# → 正确读回文件内容
```

网关侧的协议能力也逐项验证过：流式 SSE、`tools` + `eager_input_streaming: true`、
`strict: true` 工具定义、`thinking.budget_tokens`——全部 200 通过。
`max_tokens` 给到 128000（opus/sonnet）/ 64000（其余）均被接受。

## 4. 接入 cc-switch

cc-switch 同时管 `claude` 和 `pi`，但**两者的数据流方向相反**——这是本节最重要的一点：

```
claude:  cc-switch  ──写──▶  ~/.claude/settings.json     ──▶  claude
pi:      cc-switch  ◀─读──   ~/.pi/agent/models.json     ◀──  你/本脚本写这里
```

证据是 binary 里的字符串：

```
Pi providers are read from Pi's native models file
Pi providers must be added from the Pi provider page
Pi provider '...' changed outside CC Switch
Imported N Pi provider(s) from native config
```

所以给 pi 接网关，**正确做法是写 `~/.pi/agent/models.json`，让 cc-switch 导入**，
而不是去改 cc-switch 的 DB。`app_type` 白名单里已含 `pi`
（`must be 'claude', ..., 'hermes', or 'pi'`），`~/.cc-switch/settings.json` 的
`visibleApps.pi` 也已是 `true`。

### 4.1 claude（cc-switch 写 settings.json）

cc-switch（v3.20.0，`~/.cc-switch/cc-switch.db`）的 provider 存储结构极简：

```sql
sqlite> select id, app_type, settings_config from providers;
claude-official|claude|{"env":{}}
```

切换 provider 的本质就是把 `settings_config.env` 写进 `~/.claude/settings.json`。
所以在 CC Switch 里新建一个 Claude provider，配置填：

```json
{
  "env": {
    "ANTHROPIC_BASE_URL": "http://127.0.0.1:<port>",
    "ANTHROPIC_AUTH_TOKEN": "placeholder",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "claude-opus-5-5",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "claude-sonnet-5-5",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "claude-haiku-5-5"
  }
}
```

端口若变化，用 `tclaude-proxy sync-ccswitch claude --apply` 一条命令同步，它会同时改两处：

- `~/.claude/settings.json`（备份为 `settings.json.bak`）；
- cc-switch 数据库里的 provider。这一步会先用 sqlite 备份 API 备份到
  `~/.cc-switch/backups/cc-switch.db.pre-port-fix-<时间戳>`，再**正常退出 CC Switch**
  （app 在内存里持有 provider 列表，不退出就改，下次保存会被它写回旧值），只改
  `env.ANTHROPIC_BASE_URL` 这一个键，改完**仅当它原本在运行时**重新打开。
  如果 10 秒内退不掉，脚本放弃修改并报错，不会和 app 抢写数据库。

只会改 `ANTHROPIC_BASE_URL` 已经是 `127.0.0.1` / `localhost` 的 provider，指向第三方地址的
provider 不动；不带 `--apply` 只预览。改数据库用的是 python `sqlite3` 的参数化查询，
provider id 不会被拼进 SQL。

Opus / Sonnet 故意**不带 `[1m]`**：上游只注册了 5.5 的裸 id，`claude-*-5-5[1m]`
会 400 `service info not found`。窗口仍是 1M，不是降级（见 §3 / §6⑧）。
Haiku 保持 4-5 —— 这个网关上没有 haiku 5.5。

### 4.2 pi（cc-switch 读 models.json）

一条命令搞定，不需要手写 JSON：

```bash
tclaude-proxy sync-ccswitch pi           # 预览
tclaude-proxy sync-ccswitch pi --apply   # 写入 ~/.pi/agent/models.json
```

写进去的 provider 长这样（模型清单由脚本从 `/v1/models` 动态生成）：

```json
{
  "providers": {
    "tclaude": {
      "baseUrl": "http://127.0.0.1:<port>",
      "api": "anthropic-messages",
      "apiKey": "placeholder",
      "headers": {
        "Authorization": "Bearer placeholder",
        "x-api-key": "",
        "X-Claude-Code-Session-Id": "pi-tclaude-gateway"
      },
      "compat": { "supportsStrictTools": true },
      "models": [{ "id": "claude-sonnet-5[1m]", "contextWindow": 1000000, "...": "..." }]
    }
  }
}
```

**`"x-api-key": ""` 不是笔误，是本次接入唯一的真坑，详见 §4.3。**

脚本 upsert `providers.tclaude`，安装了 `tcodex` 时还会同步 `providers.tcodex`，pi 已有的其它 provider
（openrouter / deepseek 等）原样保留；若该 key 已被指向某个第三方地址，则跳过不动。

启动默认模型（`defaultProvider` / `defaultModel` 在 `~/.pi/agent/settings.json`）
**脚本不碰**——那个文件 cc-switch 也在管。自己选：

```bash
pi          # 进 TUI → /model → 选 tclaude/... → Ctrl+S 存为默认
```

或直接在命令行指定：

```bash
pi --provider tclaude --model 'claude-sonnet-5[1m]'
pi --provider tcodex --model gpt-6.1-sol
```

方括号 `[1m]` 不会被当成 glob 吃掉，实测可直接选中。

最后打开 CC Switch → Pi 页，确认 `tclaude` / `tcodex` provider 已被导入
（cc-switch 是**打开该页时**才读 models.json，不是后台常驻同步）。

### 4.2.1 tcodex 的进程网关

tcodex 0.1.7 的 HTTP 网关跟随进程退出，每次启动随机分配端口和本地 bearer token。
脚本启动独立的 `tcodex app-server --listen unix://...`，用私有 Unix socket
保持进程存活，不依赖正在使用的交互式 tcodex 终端。现有 launchd agent 每 5 分钟
运行的 `tclaude-proxy ensure` 同时检查两个网关。

`script/lib/tclaude-proxy/tcodex.py` 管理这个进程，运行状态位于
`~/.tclaude/tcli/tcodex-proxy/`：目录权限 0700，含临时令牌的 `metadata.json`
权限 0600，`gateway.log` 记录启动错误。它只从自己启动的进程子树读取网关参数，
不会读取上游 SSO 凭证。Pi 的 `apiKey` 使用请求时执行的命令读取本地令牌，
`models.json` 只保存命令，不保存令牌。

Pi 使用 `openai-responses`，`baseUrl` 是网关根地址；请求路径为 `/responses`，
加 `/v1` 会返回 400。网关要求 `session_id` 和每次请求独立的
`X-Conversation-Request-ID`。模型列表从鉴权后的 `/v1/models` 读取，使用其
`context_window`、`input_modalities` 和 `supported_reasoning_levels`，不从模型名称猜限制。
目录未提供最大输出长度时，Pi 使用保守的 16384。

```bash
tclaude-proxy ensure tcodex             # 启动或检查 tcodex 网关
tclaude-proxy status                    # 两个网关
tclaude-proxy status tcodex             # 只检查 tcodex
tclaude-proxy url tcodex                # 当前 tcodex 根地址
tclaude-proxy sync-ccswitch pi --apply   # 同步两个 provider，原文件备份为 models.json.bak
```

后台网关重启会刷新已配置 tcodex provider 的端口；正在运行的 Pi 打开 `/model`
重读 `models.json`。tclaude 和 tcodex 一样，`ensure` 每次都会用网关上最新的
`/v1/models` 刷新**已存在**的 provider（launchd 每 5 分钟一次），所以上游增删模型
会自动跟进，只在确有变化时改写并打印；首次创建 provider 仍需 `--apply`。
初次预览前先执行 `ensure tcodex`；预览不启动进程或写配置。
离线回归测试：`python3 -B script/lib/tclaude-proxy/proxy_test.py`。

### 4.3 坑：pi 的 `x-api-key` 会被网关拒掉

pi 的 Anthropic SDK（stainless 0.91.1）用 `x-api-key` 鉴权，而网关只认
`Authorization: Bearer`。用日志反代抓到 pi 实际发出的头：

```
x-api-key: placeholder
User-Agent: pi (darwin 25.6.0; arm64)
anthropic-beta: interleaved-thinking-2025-05-14
```

逐项 bisect 的结果：

| 请求头                                    | 结果                               |
| ----------------------------------------- | ---------------------------------- |
| `Authorization: Bearer placeholder`       | **200**                            |
| `x-api-key: placeholder`                  | 401 `{"message":"invalid_format"}` |
| 两个都发                                  | **401** ← `x-api-key` 有毒         |
| `Authorization` + `x-api-key: ""`（空值） | **200**                            |

**光加 `Authorization` 不够**，必须同时把 `x-api-key` 置成空串才能压掉 SDK 那个头。
`doctor` 第 7 项会单独校验这一点，因为它从 URL 上完全看不出来，缺了就是必 401。

另外 `X-Claude-Code-Session-Id` **可以是任意固定字符串**，不必是 UUID
（实测同一个值复用多次都返回 200）。这是 pi 能接进来的前提——models.json 的
`headers` 是静态的，没有「每会话生成一个动态值」的机制。

### cc-switch 自带的代理层

数据库里还有 `proxy_config` 表，说明 cc-switch **自己也有**一套本地代理，
默认监听 `127.0.0.1:15721`，带故障转移 / 熔断 / 成本统计：

```
proxy_enabled=0  listen_port=15721  auto_failover_enabled=0
max_retries=6    circuit_failure_threshold=8   pricing_model_source=response
```

当前 `settings.json` 里 `enableLocalProxy: false`，关着。若开启则形成两层代理：

```
claude → 15721 (cc-switch) → <tclaude port> → copilot.tencent.com
```

好处是能拿到 token 用量与成本统计（`proxy_request_logs` 表，目前为空）。
代价是多一跳、多一个故障点。建议先跑通单层再考虑。

## 5. 操作步骤

### 前置：PATH

`.zshrc` 里已加入（新开 shell 生效，或 `source ~/.zshrc`）：

```bash
export PATH="$HOME/.dotfiles/script:$PATH"
```

之后 `tclaude-proxy` / `tclaude-proxy-agent.sh` 可直接调用，无需全路径。

`script/tclaude-proxy` 保留命令帮助和入口，实现在 `script/lib/tclaude-proxy/`：

| 文件 | 职责 |
| --- | --- |
| `cli.sh` | 命令分发、共享输出和网关选择 |
| `tclaude.sh` | tclaude daemon 体检、Claude / Pi 配置同步 |
| `tcodex.py` | tcodex 进程网关、模型目录、Pi 动态凭据 |
| `agent.sh` | launchd 安装、状态和卸载 |
| `logs.py` | 两个网关及守护日志，输出前隐藏凭据 |
| `proxy_test.py` | 离线回归测试 |

搬迁 `tcodex.py` 后，已有 Pi 配置中的动态命令也需要刷新；运行一次
`tclaude-proxy sync-ccswitch pi --apply`，再用 `doctor` 检查。

### 前置：确认 daemon 活着

daemon 由 `tclaude` 启动时拉起。若从没跑过 `tclaude`，先跑一次让它起来：

```bash
tclaude-proxy status      # healthy 就行
tclaude-proxy start       # 不 healthy 时用这个拉起；ensure 是同义命令
```

`start` / `ensure` 报错且提示未登录，则先 `tclaude login`。

### 步骤 1：拿到当前端口

```bash
tclaude-proxy url         # → http://127.0.0.1:<port>
```

**不要凭记忆填端口**，每次都用这个命令取（原因见 §2）。

### 步骤 2a：在 CC Switch 里新建 Claude provider

打开 CC Switch → Claude 分类 → 新增供应商，配置填：

```json
{
  "env": {
    "ANTHROPIC_BASE_URL": "http://127.0.0.1:<port>",
    "ANTHROPIC_AUTH_TOKEN": "placeholder",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "claude-opus-5-5",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "claude-sonnet-5-5",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "claude-haiku-5-5"
  }
}
```

`ANTHROPIC_BASE_URL` 换成步骤 1 的实际输出。名字建议叫 `tclaude-gateway`，
一眼能看出走的是内部网关。Opus / Sonnet 不带 `[1m]` 是故意的——5.5 的 `[1m]`
变体上游没注册（§6⑧），窗口仍是 1M。

> `ANTHROPIC_AUTH_TOKEN` 填 `placeholder` 就行，**这不是密钥**。
> 真 token 由 daemon 注入，客户端不需要任何凭证（见 §1）。

### 步骤 2b：给 pi 接上（不用手写 JSON）

```bash
tclaude-proxy sync-ccswitch pi --apply
```

然后打开 CC Switch → Pi 页确认已导入。细节和为什么方向是反的见 §4.2。

### 步骤 3：切过去并验证

在 CC Switch 里点选该 provider，然后：

```bash
tclaude-proxy doctor
```

安装 tcodex 时共八项检查。第 6 / 7 项分别检查 `~/.claude/settings.json` 与
`~/.pi/agent/models.json` 是否真的指向了当前端口
——这是确认写入成功的最快方式。

### 日常使用

```bash
claude                    # 正常用，走内部网关
pi                        # /model 可选 tclaude 或 tcodex
tclaude-proxy status      # 出问题先看这个
tclaude-proxy doctor      # 完整体检
tclaude-proxy logs        # 最近 30 行守护及网关日志，隐藏凭据
```

### 端口漂移后的修复

`claude` / `pi` 突然连不上，先查端口是否变了：

```bash
tclaude-proxy sync-ccswitch                 # 只预览，claude + pi 都查
tclaude-proxy sync-ccswitch --apply         # 两个都写
tclaude-proxy sync-ccswitch pi --apply      # 只写 pi
tclaude-proxy sync-ccswitch claude --apply  # 只写 claude
```

`--apply` 会顺手备份到 `*.bak`。两个 app 的善后不一样：

- **claude**：改的是 `~/.claude/settings.json`，**CC Switch 里存的 provider 配置仍是旧端口**，
  下次切换会覆盖回去——所以记得回 CC Switch 把 provider 里的 URL 也改掉。
- **pi**：改的是 `~/.pi/agent/models.json`，而 cc-switch 是**读**这个文件的，
  所以不存在被覆盖的问题，下次打开 Pi 页会读到新端口。

### 其它用法

```bash
eval "$(tclaude-proxy env)"   # 只给当前 shell 导出，不碰任何配置文件
```

### 可选：装 launchd 守护

不装也能用，代价是 daemon 挂掉后要手动 `tclaude-proxy start`。要装：

```bash
tclaude-proxy agent install     # 开机自启 + 每 5 分钟检查
tclaude-proxy agent status
tclaude-proxy logs
tclaude-proxy agent uninstall   # 卸载，不影响 daemon 本身
```

`tclaude-proxy-agent.sh install|status|logs|uninstall` 继续作为兼容入口。
launchd 仍调用 `script/tclaude-proxy ensure`，检查间隔 300 秒。

## 6. 坑与限制

**① daemon 生命周期不由你控制。**
它由 `tclaude` 启动时 `ensureRunning()` 拉起。若你只用原生 `claude` 而从不跑 `tclaude`，
daemon 挂掉后无人重启 → 这正是 `tclaude-proxy-agent.sh` 存在的理由。

**② 端口可能变化。** 见 §2。始终从 `tcli/daemon/metadata.json` 读取。
`tclaude-proxy sync-ccswitch` 会在端口漂移后重写配置（claude 与 pi 都管）。

**③ 401 会触发强制登出。** 转发层：

```js
401 === ea.status && this.handleSessionExpiry();
//   → userSessionProvider.logout()
//   → "Session expired. Please re-run the command to sign in again."
```

上游返回 401 时 daemon 会主动清掉本地登录态，需重新 `tclaude login`。
**守护脚本不能靠重启解决这个问题**——重启后依然未登录。故 `doctor` 会区分
"daemon 挂了"（可自动修）与"登录态失效"（必须人工 `tclaude login`）。

**④ `X-Claude-Code-Session-Id` 必需。** 原生 claude 自带；但自己写 curl / SDK 调用时必须补上，
否则一律 `{"error":{"message":"Failed to reach upstream gateway","type":"upstream_error"}}`
——这个错误信息**具有误导性**，真实原因只在 `~/.tclaude/logs/<date>/*.log` 里。

**⑤ tcodex 使用自己的网关。** Pi 的 `tcodex` provider 通过 OpenAI Responses 协议
连接独立后台进程，`tclaude` provider 通过 Anthropic 协议连接原 daemon。
两个入口由同一套脚本维护，见 §4.2.1；tcodex 登录失效时运行 `tcodex login`，
再运行 `tclaude-proxy ensure tcodex`。

**⑥ 重启 daemon 会中断正在运行的会话。** 包括通过该 daemon 运行的 Claude Code 自身。
`restart` 前先确认没有活跃会话。

**⑦ pi 的 `x-api-key` 必须置空。** 详见 §4.3——这是 pi 接入唯一的真坑，
且从配置上看不出来（URL 完全正确也会 401）。`doctor` 第 7 项专门查这个。
若哪天有人"顺手清理"掉 `models.json` 里那行看起来多余的 `"x-api-key": ""`，
pi 会立刻全线 401 `invalid_format`。

**⑧ `claude-opus-5-5[1m]` / `claude-sonnet-5-5[1m]` 上游未 provision，改用不带后缀的 5.5。**
网关 `/v1/models` 报了它们，但实际请求返回 400 `service info not found`（见 §3）。
**去掉 `[1m]` 就能用，且上下文仍然是 1M**——上限实测就是 1000000 tokens，
不是"降级到 200K"；原生 claude 也把两个 id 当同一个 1M 模型（见 §3）。
属网关侧配置缺失，本地无法绕过，但**只有 `[1m]` 变体受影响**，5.5 本身可用。
pi 的模型清单里两个 id 都有，选不带后缀的那个。

**⑨ pi 的默认模型要自己设。** `sync-ccswitch pi` **故意不碰**
`~/.pi/agent/settings.json` 的 `defaultProvider` / `defaultModel`
（那个文件 cc-switch 也在管，少一处冲突面）。在 pi 里 `/model` 选好后
`Ctrl+S` 存成默认，或每次 `pi --provider tclaude --model ...`。

**⑩ cc-switch 读 pi 配置是懒加载的。** 写完 `models.json` 后要**打开 CC Switch 的
Pi 页**才会导入，不是后台常驻同步。`providers` 表里 `app_type='pi'` 为 0 行
不代表配置有问题——`tclaude-proxy doctor` 第 7 项才是判断依据。

## 7. 参考

| 路径                                                           | 说明                                        |
| -------------------------------------------------------------- | ------------------------------------------- |
| `/opt/homebrew/lib/node_modules/@tencent/tclaude/product.json` | 端点、模型表、鉴权配置                      |
| `~/.tclaude/tcli/daemon/metadata.json`                         | 当前 daemon pid / port / url（0.1.9+）；旧版为 `~/.tclaude/daemon.json` |
| `~/.tclaude/logs/<date>/*.log`                                 | daemon 日志（转发失败的真实原因在这里）     |
| `~/.cc-switch/cc-switch.db`                                    | cc-switch provider / proxy 配置（SQLite）   |
| `~/.cc-switch/settings.json`                                   | `enableLocalProxy` / `visibleApps` 等开关   |
| `~/.pi/agent/models.json`                                      | pi 的 provider 定义（cc-switch **读**这里） |
| `~/.pi/agent/settings.json`                                    | pi 的 `defaultProvider` / `defaultModel`    |
| `<pi 安装目录>/docs/models.md`                                 | `models.json` 全部字段与 `compat` 语义      |
