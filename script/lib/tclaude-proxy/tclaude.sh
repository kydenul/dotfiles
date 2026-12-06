#!/usr/bin/env bash
# tclaude daemon checks and Claude / Pi configuration.

# ── Constants (extracted from tclaude bundle module 50092) ───────────────────
TCLAUDE_DIR="$HOME/.tclaude"
# 0.1.9 moved the daemon state under tcli/. The pre-0.1.9 daemon.json is NOT
# cleaned up on upgrade and keeps its last 0.1.8 contents (stale pid/version), so
# the new file must win whenever it exists.
DAEMON_META_NEW="$TCLAUDE_DIR/tcli/daemon/metadata.json"
DAEMON_META_LEGACY="$TCLAUDE_DIR/daemon.json"
HEALTH_PATH="/__tclaude/health"
CCSWITCH_DB="${CCSWITCH_DB:-$HOME/.cc-switch/cc-switch.db}"
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
# pi-coding-agent (`pi`). PI_CODING_AGENT_DIR is pi's own override for its config
# directory, so honour it rather than hardcoding ~/.pi/agent.
PI_DIR="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
PI_MODELS="$PI_DIR/models.json"
PI_PROVIDER_KEY="tclaude"

# The gateway rejects requests without X-Claude-Code-Session-Id, but does not
# require a UUID — a fixed string is accepted and can be reused across requests.
# That matters because models.json headers are static; there is no hook for
# minting a per-session value.
PI_SESSION_ID="pi-tclaude-gateway"

# The literal token tclaude injects — auth happens inside the daemon, so any
# value works. Kept as a constant to document that this is not a secret.
PLACEHOLDER_TOKEN="placeholder"

# ── Daemon introspection ────────────────────────────────────────────────────

# Path of the daemon metadata file currently in use. Resolved on every call: a
# `tclaude daemon restart` from an older layout can create the new file mid-run.
# When neither exists the new path is returned, so error messages name the file
# a current tclaude would write.
daemon_meta_file() {
    if [ -f "$DAEMON_META_NEW" ]; then
        echo "$DAEMON_META_NEW"
    elif [ -f "$DAEMON_META_LEGACY" ]; then
        echo "$DAEMON_META_LEGACY"
    else
        echo "$DAEMON_META_NEW"
    fi
}

# Read a key out of the daemon metadata. Returns empty string when absent/unparseable.
daemon_meta() {
    local key="$1" file
    file="$(daemon_meta_file)"
    [ -f "$file" ] || return 0
    python3 - "$file" "$key" <<'PY' 2>/dev/null || true
import json, sys
try:
    with open(sys.argv[1]) as f:
        print(json.load(f).get(sys.argv[2], ""))
except Exception:
    pass
PY
}

daemon_url() { daemon_meta url; }
daemon_port() { daemon_meta port; }
daemon_pid() { daemon_meta pid; }

# Probe /__tclaude/health. Success only when the daemon answers {"ok":true}.
daemon_healthy() {
    local url
    url="$(daemon_url)"
    [ -n "$url" ] || return 1
    curl -fsS --max-time 5 "${url}${HEALTH_PATH}" 2>/dev/null |
        grep -q '"ok":[[:space:]]*true'
}

# Model ids as advertised by the gateway's local /v1/models handler, one per line.
gateway_models() {
    local url
    url="$(daemon_url)"
    [ -n "$url" ] || return 1
    curl -fsS --max-time 10 -H "Authorization: Bearer $PLACEHOLDER_TOKEN" \
        "$url/v1/models" 2>/dev/null |
        python3 -c '
import json, sys
try:
    for m in json.load(sys.stdin).get("data", []):
        # One id per line downstream, so an embedded newline would split into
        # two bogus models.
        if m.get("id") and "\n" not in m["id"]:
            print(m["id"])
except Exception:
    pass
' 2>/dev/null
}

# Where the daemon writes its own log for today, for use in error hints.
#
# The layout moved between tclaude versions: current builds use logs/tclaude/<date>/
# (gateway.log plus a per-workspace file), older ones logs/<date>/. A hint that
# names a directory which does not exist is worse than useless when the user is
# already debugging a dead daemon, so fall back rather than assuming.
daemon_log_dir() {
    local day
    day="$(date +%F)"
    if [ -d "$TCLAUDE_DIR/logs/tclaude/$day" ]; then
        echo "$TCLAUDE_DIR/logs/tclaude/$day"
    else
        echo "$TCLAUDE_DIR/logs/$day"
    fi
}

# ── pi model metadata ───────────────────────────────────────────────────────
#
# The model *list* is pulled live from /v1/models so new gateway models appear
# without editing this script. Only the per-family metadata pi needs (and the
# gateway does not report) lives here, matched by longest id prefix.
#
# Fields: prefix | contextWindow | maxTokens | vision | allowEmptySignature
#
# contextWindow is the *base* window; an id ending in the gateway's `[1m]`
# marker overrides it to 1000000. That keeps claude-sonnet-4-6 (200K) and
# claude-sonnet-4-6[1m] (1M) correct from a single row.
#
# Every model the gateway exposes accepted thinking.budget_tokens when probed,
# so reasoning is true across the board and is not a column.
#
# allowEmptySignature: hy4*, kimi-k3 and echo stream thinking blocks whose
# `signature` is an empty string. Without this flag pi downgrades those blocks
# to plain text. glm-*, deepseek and claude-* send real signatures, so they
# must not set it. Re-probed 2026-10-30 on tclaude 0.1.10 (3 rounds, stable):
# glm-5.2 is back to real signatures (it was empty on 0.1.9, which is why it once
# had a dedicated row). Re-probed 2026-11-08 on the same build, after upstream
# renamed hy4-preview to hy4: hy4 still empty, claude-haiku-5-5 sends a real
# signature. 2026-11-21 on tclaude 0.1.11: the new claude-hy4flash is empty too
# (covered by the claude-hy4 prefix); upstream dropped hy3 and glm-5.2. Re-probed
# 2026-12-01 on tclaude 0.1.12 (all 19 advertised ids, bare and `[1m]`): hy4,
# hy4flash, echo, kimi-k3 and kimi-k3.1-pro emit no signature_delta (empty);
# glm-5.3*, deepseek-v4*, opus-4-6/4-8/5 and sonnet-4-6 sign normally. No table
# change was needed. If a glm model flips to empty again, re-add a longer prefix
# row above the `claude-glm-` one — longest prefix wins.
PI_MODEL_META=$(
    cat <<'EOF'
claude-opus-       200000  128000   true  false
claude-sonnet-     200000  128000   true  false
claude-haiku-      200000   64000   true  false
claude-deepseek-   200000   64000  false  false
claude-glm-        200000   64000  false  false
claude-kimi-       200000   64000  false   true
claude-hy4         200000   64000  false   true
claude-echo        200000   64000   true   true
EOF
)

# Model ids that work upstream but are absent from /v1/models.
#
# 5.5 is advertised only as `claude-sonnet-5-5[1m]` / `claude-opus-5-5[1m]`, and
# those `[1m]` variants are NOT registered upstream — the daemon rewrites them
# to `claude-*-5.5-1m`, which APISIX answers with 400 11102 "service info not
# found". The bare ids are registered and return 200.
#
# Dropping the suffix does not cost context: upstream enforces the same 1M cap
# on the bare id. Measured 2026-10-13, identical for both models:
#     665690 input tokens  -> 200 OK
#    1024061 input tokens  -> 400 "prompt is too long: 1024061 tokens > 1000000 maximum"
# Native claude agrees — its model table gives claude-sonnet-5-5 a
# context.window of 1e6 with native_1m, and maps the bare and `[1m]` ids to the
# same model object, so the client does not auto-compact early either.
#
# Listed explicitly rather than derived from every `[1m]` id because the window
# here is measured, not assumed: an unmeasured bare id may well be a 200K
# service, and telling pi otherwise would push it past a real limit.
#
# Fields: id | contextWindow | maxTokens | vision
PI_EXTRA_MODELS=$(
    cat <<'EOF'
claude-sonnet-5-5  1000000  128000  true
claude-opus-5-5    1000000  128000  true
EOF
)

# Advertised by /v1/models but rejected upstream (400 11102 "service info not
# found"; re-verified 2026-12-01 on tclaude 0.1.12). Left in pi's model list they
# are dead picker entries, and they are what PI_EXTRA_MODELS replaces. Every other
# `[1m]` id the gateway lists — and its bare form — returns 200.
# Drop an id from here once upstream registers it.
PI_EXCLUDE_MODELS=$(
    cat <<'EOF'
claude-sonnet-5-5[1m]
claude-opus-5-5[1m]
EOF
)

# ── Commands ────────────────────────────────────────────────────────────────

cmd_port() {
    local port
    port="$(daemon_port)"
    [ -n "$port" ] || {
        error "Daemon not running (no $(daemon_meta_file)). Run: tclaude-proxy ensure"
        exit 1
    }
    echo "$port"
}

cmd_url() {
    local url
    url="$(daemon_url)"
    [ -n "$url" ] || {
        error "Daemon not running (no $(daemon_meta_file)). Run: tclaude-proxy ensure"
        exit 1
    }
    echo "$url"
}

cmd_env() {
    local url
    url="$(cmd_url)"
    cat <<EOF
export ANTHROPIC_BASE_URL="$url"
export ANTHROPIC_AUTH_TOKEN="$PLACEHOLDER_TOKEN"
EOF
}

cmd_status() {
    local meta_file
    meta_file="$(daemon_meta_file)"
    if [ ! -f "$meta_file" ]; then
        warn "Daemon not running — $meta_file absent"
        return 1
    fi

    local url pid port
    url="$(daemon_url)"
    pid="$(daemon_pid)"
    port="$(daemon_port)"

    # An unparseable/truncated metadata file is a realistic crash artifact.
    if [ -z "$url" ]; then
        error "$meta_file unreadable or missing 'url' — corrupt metadata"
        warn "recover with: tclaude-proxy ensure"
        return 1
    fi

    echo -e "${BOLD}url${NC}      $url"
    echo -e "${BOLD}pid${NC}      $pid"
    echo -e "${BOLD}port${NC}     $port"

    if daemon_healthy; then
        success "healthy"
        return 0
    fi

    # Distinguish a stale metadata file from a hung process.
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        error "process alive but $HEALTH_PATH not responding — daemon hung"
    else
        error "process dead — stale metadata"
    fi
    return 1
}

# Bring the daemon up if it is not already healthy.
#
# We deliberately do NOT spawn `node tclaude __tclaude_daemon` ourselves.
# tclaude's own ensureRunning() takes a start lock (~/.tclaude/locks/daemon.lock),
# probes/persists the port, and waits for a readiness handshake on stdout.
# Reimplementing that invites double-start races, so we go through the wrapper's
# own manager: `tclaude daemon <stop|restart|status>` (see `tclaude --help`).
#
# NOT `tclaude -v`. That flag is documented as "Show wrapper and Claude Code
# versions" and short-circuits to printing a banner — it never touches the
# daemon. Using it here turned this function into a pure observer: it could only
# ever report a daemon some human had already started, and reported failure
# whenever none was running (1977 "already healthy" vs 19 straight failures).
cmd_ensure() {
    if daemon_healthy; then
        success "daemon already healthy at $(daemon_url)"
        refresh_pi_claude
        return 0
    fi

    need tclaude
    info "daemon not healthy — restarting via tclaude daemon"

    # Capture the output to a FILE — never with $(...) and never through a pipe.
    # The daemon this spawns is detached but inherits our stdout/stderr, so a
    # pipe never reaches EOF and the shell blocks forever. Under launchd that is
    # a permanently hung job, not a failed one that retries in 5 minutes.
    local out_file rc=0
    out_file="$(mktemp "${TMPDIR:-/tmp}/tclaude-ensure.XXXXXX")"
    tclaude daemon restart >"$out_file" 2>&1 || rc=$?

    local healthy=0
    if daemon_healthy; then
        healthy=1
    fi

    if [ "$healthy" -eq 1 ]; then
        success "daemon up at $(daemon_url)"
    else
        # Re-probing above re-read the daemon metadata, so a daemon that came up on a
        # new port would already be visible — this is genuinely dead, not a
        # stale-metadata artifact.
        if [ "$rc" -ne 0 ]; then
            error "tclaude daemon restart failed (exit $rc)"
        else
            error "daemon restart succeeded but $HEALTH_PATH is not responding"
        fi
        if [ -s "$out_file" ]; then
            tail -20 "$out_file" | sed 's/^/         /'
        fi
        warn "if you were logged out, run: tclaude login"
        warn "daemon logs: $(daemon_log_dir)/"
    fi

    rm -f "$out_file"

    if [ "$healthy" -eq 1 ]; then
        # A restart can come back on a different port, so refresh the provider
        # here rather than waiting for the next five-minute tick.
        refresh_pi_claude
        return 0
    fi
    return 1
}

cmd_doctor() {
    local rc=0

    section "1. tclaude CLI"
    if command -v tclaude >/dev/null 2>&1; then
        success "$(command -v tclaude) — $(tclaude -v 2>&1 | head -1)"
    else
        error "tclaude not installed"
        rc=1
    fi

    section "2. Daemon"
    cmd_status || rc=1

    section "3. Local /v1/models"
    local url
    url="$(daemon_url)"
    if [ -n "$url" ]; then
        local models
        models="$(curl -fsS --max-time 8 \
            -H "Authorization: Bearer $PLACEHOLDER_TOKEN" \
            "$url/v1/models" 2>/dev/null || true)"
        if [ -n "$models" ]; then
            success "reachable"
            echo "$models" | python3 -c '
import json, sys
try:
    for m in json.load(sys.stdin).get("data", []):
        print("         -", m.get("id"))
except Exception:
    print("         (unparseable response)")
' 2>/dev/null || true
        else
            error "/v1/models unreachable"
            rc=1
        fi
    else
        warn "skipped — no daemon url"
        rc=1
    fi

    section "4. Upstream reachability"
    local code
    code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 \
        https://copilot.tencent.com/ 2>/dev/null || echo 000)"
    if [ "$code" = "000" ]; then
        error "copilot.tencent.com unreachable — check VPN / iOA"
        rc=1
    else
        success "copilot.tencent.com → HTTP $code"
    fi

    section "5. End-to-end /v1/messages"
    if [ -n "$url" ]; then
        local out
        # X-Claude-Code-Session-Id is mandatory; without it the gateway returns
        # a misleading "Failed to reach upstream gateway".
        out="$(curl -fsS --max-time 60 -X POST "$url/v1/messages" \
            -H "Content-Type: application/json" \
            -H "Authorization: Bearer $PLACEHOLDER_TOKEN" \
            -H "anthropic-version: 2023-06-01" \
            -H "X-Claude-Code-Session-Id: $(uuidgen 2>/dev/null || echo 11111111-2222-3333-4444-555555555555)" \
            -d '{"model":"claude-haiku-5-5","max_tokens":32,"messages":[{"role":"user","content":"Reply with exactly: PROXY_OK"}]}' \
            2>/dev/null || true)"
        if echo "$out" | grep -q "PROXY_OK"; then
            success "round-trip OK"
        elif echo "$out" | grep -q "upstream_error"; then
            error "upstream rejected the request"
            warn "most likely logged out — run: tclaude login"
            warn "real reason in: $(daemon_log_dir)/"
            rc=1
        else
            error "unexpected response:"
            echo "         ${out:0:200}"
            rc=1
        fi
    else
        warn "skipped — no daemon url"
        rc=1
    fi

    section "6. cc-switch wiring (claude)"
    if [ -f "$CLAUDE_SETTINGS" ] && [ -n "$url" ]; then
        local configured
        configured="$(python3 - "$CLAUDE_SETTINGS" <<'PY' 2>/dev/null || true
import json, sys
try:
    with open(sys.argv[1]) as f:
        print(json.load(f).get("env", {}).get("ANTHROPIC_BASE_URL", ""))
except Exception:
    pass
PY
)"
        if [ -z "$configured" ]; then
            warn "$CLAUDE_SETTINGS has no ANTHROPIC_BASE_URL (using official API)"
        elif [ "$configured" = "$url" ]; then
            success "settings.json points at $url"
        else
            warn "settings.json points at $configured but daemon is at $url"
            warn "run: tclaude-proxy sync-ccswitch claude"
            rc=1
        fi
    else
        warn "skipped"
    fi

    section "7. pi wiring"
    if ! command -v pi >/dev/null 2>&1; then
        warn "pi not installed — skipped"
    elif [ ! -f "$PI_MODELS" ]; then
        warn "$PI_MODELS not found"
        warn "run: tclaude-proxy sync-ccswitch pi --apply"
    elif [ -z "$url" ]; then
        warn "skipped — no daemon url"
        rc=1
    else
        # Report baseUrl and the x-api-key override separately: a missing/non-empty
        # x-api-key is a guaranteed 401, and is invisible from the URL alone.
        local pi_state
        pi_state="$(python3 - "$PI_MODELS" "$PI_PROVIDER_KEY" <<'PY' 2>/dev/null || true
import json, sys
try:
    with open(sys.argv[1]) as f:
        p = (json.load(f).get("providers") or {}).get(sys.argv[2])
    if not isinstance(p, dict):
        print("MISSING")
    else:
        headers = p.get("headers") or {}
        suppressed = "yes" if headers.get("x-api-key", None) == "" else "no"
        print(f"{p.get('baseUrl','')}\t{suppressed}\t{len(p.get('models') or [])}")
except Exception:
    print("UNREADABLE")
PY
)"
        case "$pi_state" in
        MISSING)
            warn "no '$PI_PROVIDER_KEY' provider in $PI_MODELS"
            warn "run: tclaude-proxy sync-ccswitch pi --apply"
            ;;
        UNREADABLE | "")
            error "$PI_MODELS unreadable"
            rc=1
            ;;
        *)
            local pi_url pi_suppressed pi_count
            pi_url="$(printf '%s' "$pi_state" | cut -f1)"
            pi_suppressed="$(printf '%s' "$pi_state" | cut -f2)"
            pi_count="$(printf '%s' "$pi_state" | cut -f3)"

            if [ "$pi_url" = "$url" ]; then
                success "models.json points at $url ($pi_count models)"
            else
                warn "models.json points at $pi_url but daemon is at $url"
                warn "run: tclaude-proxy sync-ccswitch pi --apply"
                rc=1
            fi

            if [ "$pi_suppressed" = "yes" ]; then
                success "x-api-key suppressed (required — see docs)"
            else
                error "x-api-key not suppressed — pi will get 401 invalid_format"
                warn "run: tclaude-proxy sync-ccswitch pi --apply"
                rc=1
            fi
            ;;
        esac
    fi

    if command -v tcodex >/dev/null 2>&1; then
        section "8. tcodex gateway and pi wiring"
        tcodex_proxy doctor || rc=1
    fi

    echo ""
    if [ "$rc" -eq 0 ]; then
        success "${BOLD}all checks passed${NC}"
    else
        error "${BOLD}some checks failed${NC} — see above"
    fi
    return "$rc"
}

# Rewrite the proxy provider's port in ~/.claude/settings.json and in cc-switch's
# DB (backed up first; cc-switch is quit and relaunched around the edit).
#
# Dry-run by default: pointing settings.json at the internal gateway changes
# which backend every `claude` invocation talks to, so it requires --apply.
# Only touches entries that are unset or already a 127.0.0.1 tclaude URL, so it
# will never clobber an official-API or third-party provider.
sync_claude() {
    local apply="$1"
    local url

    # Explicit guard, not `set -e`: these functions are invoked as `sync_x || rc=1`,
    # and bash disables errexit inside a function called from a `&&`/`||` list. A
    # failing cmd_url would otherwise fall through and write an empty base URL.
    url="$(cmd_url)" || return 1
    [ -n "$url" ] || return 1

    section "claude"
    info "daemon url: $url"

    # ── ~/.claude/settings.json ─────────────────────────────────────────────
    if [ -f "$CLAUDE_SETTINGS" ]; then
        python3 - "$CLAUDE_SETTINGS" "$url" "$PLACEHOLDER_TOKEN" "$apply" <<'PY'
import json, sys, shutil

path, url, token, apply = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4] == "1"
with open(path) as f:
    data = json.load(f)

env = data.setdefault("env", {})
current = env.get("ANTHROPIC_BASE_URL", "")

# Only rewrite when it is absent or already a local tclaude proxy.
if current and "127.0.0.1" not in current and "localhost" not in current:
    print(f"         SKIP  third-party endpoint left alone: {current}")
    sys.exit(0)

if current == url:
    print("         NOOP  already correct")
    sys.exit(0)

if not apply:
    print(f"         WOULD SET  {current or '(unset)'} -> {url}")
    sys.exit(0)

shutil.copy2(path, path + ".bak")
env["ANTHROPIC_BASE_URL"] = url
env.setdefault("ANTHROPIC_AUTH_TOKEN", token)
with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
print(f"         UPDATED  {current or '(unset)'} -> {url}  (backup: {path}.bak)")
PY
    else
        warn "$CLAUDE_SETTINGS not found — skipping"
    fi

    # ── cc-switch DB ────────────────────────────────────────────────────────
    if [ ! -f "$CCSWITCH_DB" ]; then
        warn "cc-switch db not found — skipping"
        return 0
    fi

    local scan
    scan="$(ccswitch_providers scan "$url")" || {
        warn "could not read cc-switch db — skipping"
        return 0
    }

    if [ "$scan" = "NONE" ]; then
        info "no local-proxy provider in cc-switch yet"
        echo ""
        echo "  Add a Claude provider in CC Switch with this config:"
        echo ""
        cat <<EOF
  {
    "env": {
      "ANTHROPIC_BASE_URL": "$url",
      "ANTHROPIC_AUTH_TOKEN": "$PLACEHOLDER_TOKEN",
      "ANTHROPIC_DEFAULT_OPUS_MODEL": "claude-opus-5-5",
      "ANTHROPIC_DEFAULT_SONNET_MODEL": "claude-sonnet-5-5",
      "ANTHROPIC_DEFAULT_HAIKU_MODEL": "claude-haiku-5-5"
    }
  }
EOF
        return 0
    fi

    local kind pid current stale=0
    while IFS="$(printf '\t')" read -r kind pid current; do
        case "$kind" in
        OK) success "cc-switch provider '$pid' already at $url" ;;
        STALE)
            stale=$((stale + 1))
            if [ "$apply" != "1" ]; then
                echo "         WOULD SET  cc-switch provider '$pid': $current -> $url"
            fi
            ;;
        esac
    done <<<"$scan"

    [ "$stale" -gt 0 ] && [ "$apply" = "1" ] || return 0

    # cc-switch keeps the provider list in memory and writes it back, so editing
    # the DB under a running app can be undone by its next save. Quit it first
    # (graceful, via AppleScript), edit, then relaunch only if it was running.
    # If it will not quit, leave the DB alone rather than race it.
    local was_running=0 i
    if ccswitch_running; then
        was_running=1
        info "quitting CC Switch to edit its database"
        osascript -e 'tell application "CC Switch" to quit' >/dev/null 2>&1 || true
        for i in 1 2 3 4 5 6 7 8 9 10; do
            ccswitch_running || break
            sleep 1
        done
        if ccswitch_running; then
            warn "CC Switch did not quit — database left unchanged"
            warn "quit it and re-run, or update the port in the CC Switch UI to: $url"
            return 1
        fi
    fi

    local rc=0
    ccswitch_providers apply "$url" || rc=1

    if [ "$was_running" = "1" ]; then
        open -a "CC Switch" >/dev/null 2>&1 && info "CC Switch relaunched" ||
            warn "could not relaunch CC Switch — open it manually"
    fi
    return "$rc"
}

ccswitch_running() {
    pgrep -f "CC Switch.app/Contents/MacOS/cc-switch" >/dev/null 2>&1
}

# Inspect (scan) or fix (apply) the local-proxy Claude providers in cc-switch's
# DB. Uses python's sqlite3 with bound parameters rather than the sqlite3 CLI:
# the CLI would need provider ids interpolated into SQL, and it runs
# `;`-separated statements.
#
# Only providers whose ANTHROPIC_BASE_URL is already 127.0.0.1/localhost are
# considered, so a third-party provider is never rewritten. Only that one env key
# changes; the rest of settings_config (model mapping, token) is kept as is.
#
# scan  -> NONE | one line per provider: OK<TAB>id | STALE<TAB>id<TAB>current
# apply -> backs the DB up under ~/.cc-switch/backups/, then rewrites STALE rows
ccswitch_providers() {
    python3 - "$1" "$CCSWITCH_DB" "$2" <<'PY'
import json, os, sqlite3, sys, time
from urllib.parse import urlparse

mode, db, url = sys.argv[1:4]

def is_local(u):
    return urlparse(u).hostname in ("127.0.0.1", "localhost")

con = sqlite3.connect(db)
rows = []
for pid, cfg in con.execute(
        "select id, settings_config from providers where app_type = 'claude'"):
    try:
        data = json.loads(cfg)
        cur = data["env"]["ANTHROPIC_BASE_URL"]
    except (ValueError, KeyError, TypeError):
        continue
    if is_local(cur):
        rows.append((pid, data, cur))

if mode == "scan":
    if not rows:
        print("NONE")
    for pid, _, cur in rows:
        print(f"OK\t{pid}" if cur == url else f"STALE\t{pid}\t{cur}")
    sys.exit(0)

stale = [r for r in rows if r[2] != url]
if not stale:
    sys.exit(0)

backup = os.path.join(os.path.dirname(db), "backups",
                      "cc-switch.db.pre-port-fix-" + time.strftime("%Y%m%d-%H%M%S"))
os.makedirs(os.path.dirname(backup), exist_ok=True)
dst = sqlite3.connect(backup)
con.backup(dst)
dst.close()

with con:
    for pid, data, cur in stale:
        data["env"]["ANTHROPIC_BASE_URL"] = url
        con.execute("update providers set settings_config = ? where id = ? and app_type = 'claude'",
                    (json.dumps(data, separators=(",", ":"), ensure_ascii=False), pid))
        print(f"         UPDATED  cc-switch provider '{pid}': {cur} -> {url}")
print(f"         backup: {backup}")
PY
}

# Upsert the `tclaude` provider into ~/.pi/agent/models.json.
#
# NOTE the data flow here is the REVERSE of sync_claude's. For Claude, cc-switch
# writes ~/.claude/settings.json. For pi, cc-switch *reads* pi's native
# models.json and imports providers from it ("Pi providers are read from Pi's
# native models file" / "Pi providers must be added from the Pi provider page").
# So the way to wire pi up through cc-switch is to write this file and let
# cc-switch pick it up — not to touch the cc-switch DB.
#
# Only providers.tclaude is touched; pi's other providers are preserved.
#
# mode=ensure is the launchd path: refresh an existing provider only, and stay
# silent unless something actually changed.
sync_pi_claude() {
    local apply="$1" mode="${2:-interactive}"
    local existing_only=0 quiet=0 url models

    if [ "$mode" = "ensure" ]; then
        existing_only=1
        quiet=1
    fi

    # Same guard as sync_claude — see the note there.
    url="$(cmd_url)" || return 1
    [ -n "$url" ] || return 1

    if [ "$quiet" -eq 0 ]; then
        section "pi"
        info "daemon url: $url"

        if ! command -v pi >/dev/null 2>&1; then
            warn "pi not installed — continuing anyway (config is harmless until pi shows up)"
        fi
    fi

    models="$(gateway_models)"
    if [ -z "$models" ]; then
        error "could not read $url/v1/models — cannot build pi model list"
        return 1
    fi

    python3 - "$PI_MODELS" "$url" "$PLACEHOLDER_TOKEN" "$apply" \
        "$PI_PROVIDER_KEY" "$PI_SESSION_ID" "$models" "$PI_MODEL_META" "$PI_EXTRA_MODELS" \
        "$PI_EXCLUDE_MODELS" "$existing_only" "$quiet" <<'PY'
import fcntl, json, os, shutil, sys

(path, url, token, apply, key, session_id, models_raw, meta_raw, extras_raw,
 exclude_raw, existing_only, quiet) = sys.argv[1:13]
apply = apply == "1"
existing_only = existing_only == "1"
quiet = quiet == "1"

# The launchd refresh must never create pi's config; it only keeps an existing
# provider in step with the gateway.
if existing_only and not os.path.exists(path):
    sys.exit(0)

# Serialize read/merge/write with tcodex's background port refresh. Dry-run
# remains read-only. Keep the descriptor alive until this process exits.
if apply:
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    models_lock = open(path + ".lock", "a")
    fcntl.flock(models_lock, fcntl.LOCK_EX)

# ── metadata table ──────────────────────────────────────────────────────────
# prefix -> (contextWindow, maxTokens, vision, allowEmptySignature)
meta = []
for line in meta_raw.splitlines():
    parts = line.split()
    if len(parts) == 5:
        meta.append((parts[0], int(parts[1]), int(parts[2]),
                     parts[3] == "true", parts[4] == "true"))
# Longest prefix wins, so a specific row (claude-hy4) is not shadowed by a shorter one.
meta.sort(key=lambda r: len(r[0]), reverse=True)

DEFAULT = (200000, 16384, False, False)


def entry(model_id, ctx, max_tokens, vision, empty_sig):
    e = {
        "id": model_id,
        "contextWindow": ctx,
        "maxTokens": max_tokens,
        # Every gateway model accepted thinking.budget_tokens when probed.
        "reasoning": True,
        "input": ["text", "image"] if vision else ["text"],
    }
    if empty_sig:
        # This model streams thinking blocks with an empty `signature`; without
        # the flag pi converts them to plain text.
        e["compat"] = {"allowEmptySignature": True}
    return e


def describe(model_id):
    ctx, max_tokens, vision, empty_sig = DEFAULT
    for prefix, p_ctx, p_max, p_vision, p_empty in meta:
        if model_id.startswith(prefix):
            ctx, max_tokens, vision, empty_sig = p_ctx, p_max, p_vision, p_empty
            break

    # The gateway marks its long-context variants with a literal "[1m]" suffix.
    if model_id.endswith("[1m]"):
        ctx = 1000000

    return entry(model_id, ctx, max_tokens, vision, empty_sig)


excluded = {line.strip() for line in exclude_raw.splitlines() if line.strip()}
models = [
    describe(line.strip())
    for line in models_raw.splitlines()
    if line.strip() and line.strip() not in excluded
]

# Working ids the gateway does not advertise — see PI_EXTRA_MODELS. Appended only
# when absent, so this goes quiet the moment upstream lists the bare id itself.
seen = {m["id"] for m in models}
for line in extras_raw.splitlines():
    parts = line.split()
    if len(parts) != 4:
        continue
    model_id = parts[0]
    if model_id in seen:
        continue
    models.append(entry(model_id, int(parts[1]), int(parts[2]), parts[3] == "true", False))
    seen.add(model_id)

provider = {
    "baseUrl": url,
    "api": "anthropic-messages",
    "apiKey": token,
    "headers": {
        "Authorization": f"Bearer {token}",
        # NOT a typo, and not removable. pi's Anthropic SDK authenticates with
        # `x-api-key`, which this gateway rejects outright:
        #     x-api-key alone            -> 401 {"message":"invalid_format"}
        #     x-api-key + Authorization  -> 401 (x-api-key poisons the request)
        #     Authorization alone        -> 200
        # An empty value suppresses the SDK's header so only Bearer is sent.
        "x-api-key": "",
        # Mandatory upstream; any stable string works.
        "X-Claude-Code-Session-Id": session_id,
    },
    # The gateway accepted tool definitions with `strict: true`.
    "compat": {"supportsStrictTools": True},
    "models": models,
}

# ── read (or invent) the file ───────────────────────────────────────────────
data, existed = {"providers": {}}, os.path.exists(path)
if existed:
    try:
        with open(path) as f:
            data = json.load(f)
    except (OSError, ValueError) as exc:
        print(f"         ERROR  {path} is not readable JSON — leaving it alone")
        print(f"                {exc}")
        sys.exit(1)
    if not isinstance(data, dict):
        print(f"         ERROR  {path} root is not an object — leaving it alone")
        sys.exit(1)

providers = data.setdefault("providers", {})
if not isinstance(providers, dict):
    print(f"         ERROR  {path} 'providers' is not an object — leaving it alone")
    sys.exit(1)

existing = providers.get(key)
if existing is not None and not isinstance(existing, dict):
    print(f"         ERROR  {path} provider '{key}' is not an object — leaving it alone")
    sys.exit(1)

if existing_only and existing is None:
    sys.exit(0)

current = (existing or {}).get("baseUrl", "")

# Never clobber a provider someone pointed at a real remote endpoint.
if current and "127.0.0.1" not in current and "localhost" not in current:
    if not quiet:
        print(f"         SKIP  third-party endpoint left alone: {current}")
    sys.exit(0)

up_to_date = existing == provider

if up_to_date:
    if not quiet:
        print(f"         NOOP  provider '{key}' already correct ({len(models)} models)")
    sys.exit(0)

if existing is None:
    change = f"ADD  provider '{key}' -> {url}"
elif current == url:
    # Same endpoint, but headers/compat/models drifted (e.g. the gateway gained
    # a model, or someone hand-edited the auth headers).
    change = f"REFRESH  provider '{key}' config at {url}"
else:
    change = f"SET  provider '{key}'  {current or '(no baseUrl)'} -> {url}"

if not apply:
    print(f"         WOULD {change}  ({len(models)} models)")
    sys.exit(0)

parent = os.path.dirname(path) or "."
os.makedirs(parent, exist_ok=True)
backup = ""
if existed:
    shutil.copy2(path, path + ".bak")
    backup = f"  (backup: {path}.bak)"

providers[key] = provider
with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
print(f"         {change}  ({len(models)} models){backup}")
PY
}

# Keep pi's tclaude model list following the gateway, the way tcodex.py refreshes
# its provider on every ensure. Best effort: a dead gateway must not mark the
# launchd job (or `ensure`) as failed.
refresh_pi_claude() {
    sync_pi_claude 1 ensure || true
}

sync_pi() {
    local apply="$1" rc=0
    sync_pi_claude "$apply" || rc=1
    if command -v tcodex >/dev/null 2>&1; then
        section "pi (tcodex)"
        if [ "$apply" = "1" ]; then
            tcodex_proxy sync --apply || rc=1
        else
            tcodex_proxy sync || rc=1
        fi
    fi
    return "$rc"
}
