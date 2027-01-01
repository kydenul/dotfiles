#!/usr/bin/env bash
# Shared CLI dispatch for the tclaude gateway.

# ── Colors & helpers ────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

info() { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[OK]${NC}   $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*" >&2; }
error() { echo -e "${RED}[ERR]${NC}  $*" >&2; }

section() {
    echo ""
    echo -e "${CYAN}${BOLD}━━━ $* ━━━${NC}"
    echo ""
}


need() {
    command -v "$1" >/dev/null 2>&1 || {
        error "Required command not found: $1"
        exit 1
    }
}

# shellcheck source=tclaude.sh
source "$PROXY_LIB_DIR/tclaude.sh"
# shellcheck source=agent.sh
source "$PROXY_LIB_DIR/agent.sh"

cmd_gateways() {
    local command="$1" target="${2:-all}"
    case "$target" in
    tclaude | all) "cmd_$command" ;;
    *) error "expected tclaude, got '$target'"; return 1 ;;
    esac
}

cmd_agent() {
    local command="${1:-status}"
    if [ "$#" -gt 1 ]; then
        error "agent: expected one command (install, status, uninstall, logs)"
        return 1
    fi
    case "$command" in
    install | status | uninstall) "cmd_agent_$command" ;;
    logs) python3 "$PROXY_LIB_DIR/logs.py" ;;
    -h | --help | help) usage ;;
    *) error "agent: unknown command '$command'"; return 1 ;;
    esac
}

# Ports drift, so both sync paths key off the live daemon metadata rather than any
# stored value. See sync_claude / sync_pi for the per-app semantics.
cmd_sync_ccswitch() {
    need python3

    local apply=0 app="" arg
    for arg in "$@"; do
        case "$arg" in
        --apply) apply=1 ;;
        claude | pi)
            # Reject a second app rather than silently letting the last one win:
            # `sync-ccswitch claude pi --apply` must not leave claude unwritten
            # while looking like it succeeded.
            if [ -n "$app" ] && [ "$app" != "$arg" ]; then
                error "sync-ccswitch: pick one app, or none for both (got '$app' and '$arg')"
                return 1
            fi
            app="$arg"
            ;;
        "") ;;
        *)
            error "sync-ccswitch: unexpected argument '$arg'"
            echo ""
            usage
            return 1
            ;;
        esac
    done
    [ -n "$app" ] || app="all"

    [ "$apply" -eq 1 ] || warn "dry run — re-run with --apply to write changes"

    local rc=0
    case "$app" in
    claude) sync_claude "$apply" || rc=1 ;;
    pi) sync_pi "$apply" || rc=1 ;;
    all)
        sync_claude "$apply" || rc=1
        sync_pi "$apply" || rc=1
        ;;
    esac
    return "$rc"
}

usage() {
    # Bounded by line count as well as the END-USAGE sentinel: if that marker is
    # ever lost, print nothing extra rather than dumping the whole script.
    sed -n '/^# Usage:/,/^# END-USAGE/p' "$PROXY_BIN" | sed '$d; s/^# \{0,1\}//' | head -40
}

main() {
    case "${1:-status}" in
    -h | --help | help) usage; return ;;
    agent)
        shift
        case "${1:-status}" in
        -h | --help | help) usage; return ;;
        esac
        cmd_agent "$@"
        return
        ;;
    logs)
        if [ "$#" -gt 1 ]; then
            error "logs: unexpected arguments"
            return 1
        fi
        need python3
        python3 "$PROXY_LIB_DIR/logs.py"
        return
        ;;
    esac

    need curl
    need python3

    case "${1:-status}" in
    status) cmd_gateways status "${2:-all}" ;;
    port) cmd_port ;;
    url) cmd_url ;;
    env) cmd_env ;;
    start | ensure)
        if [ "$#" -gt 2 ]; then
            error "$1: expected at most one gateway (tclaude)"
            return 1
        fi
        cmd_gateways ensure "${2:-all}"
        ;;
    doctor) cmd_doctor ;;
    sync-ccswitch)
        shift
        cmd_sync_ccswitch "$@"
        ;;
    -h | --help | help) usage ;;
    *)
        error "Unknown command: $1"
        echo ""
        usage
        exit 1
        ;;
    esac
}
