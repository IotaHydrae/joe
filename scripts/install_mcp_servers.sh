#!/usr/bin/env bash
# =============================================================================
# joe install_mcp_servers — MCP 服务器安装器 (含 TUI)
# =============================================================================
# 安装并配置各种 MCP (Model Context Protocol) 服务器, 自动接入已安装的
# AI CLI (Claude Code, Codex, Gemini CLI, OpenCode, Grok Build, MiMo Code) 以及已安装的 Zed / VS Code。
# Copilot CLI 的 MCP 用 `copilot mcp add` 自行配置。
# 已有同名配置会比较命令和参数, 有变化时就地更新。
#
# 用法:
#   ./install.sh mcp                  # 默认进入 TUI, 不预选; 非交互须指定服务器
#   ./install.sh mcp --tui            # 强制进入 TUI 勾选界面
#   ./install.sh mcp --all            # 显式安装全部 MCP
#   ./install.sh mcp --list           # 列出可用 MCP 服务器及状态
#   ./install.sh mcp filesystem       # 只装 filesystem MCP
#   ./install.sh mcp git memory       # 装多个 MCP
#
# 新语法别名 (由 scripts/commands/mcp.sh 转换, 行为与上面的旧写法一致):
#   ./install.sh mcp list                    # = --list
#   ./install.sh mcp install git memory      # = git memory
#   ./install.sh mcp update filesystem       # = filesystem (重跑即刷新配置)
#
# TUI 按键: ↑/↓ 移动, PgUp/PgDn 翻页, Home/End 首尾, 空格 勾选,
#           a 全选, n 全不选, i 仅未装, 回车 开始, q 退出
#
# 新增 MCP 服务器:
#   1. 添加 install_<name>_mcp() 函数
#   2. 把 id 加入 MCP_IDS_AVAILABLE, 并在 tui_component_name 中登记
#   3. 加入参数解析 case 与主流程 case
#
# 依赖: git, curl, npx (Node 18+), python3 (Claude/MiMo 配置), 已装的 AI CLI
# 说明:
#   - 幂等: 命令和参数都没变时跳过; 变了则更新
#   - filesystem 必须用 FILESYSTEM_DIRS 指定目录, 不再默认开放整个主目录
#   - 代码智能 MCP (codebase-memory-mcp / codegraph / serena) 是三选一
#   - 所有外网下载尊重 https_proxy/http_proxy 环境变量
#   - npx 一律带 --prefer-offline, 避免无代理时联网检查超时
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# 配置
# ---------------------------------------------------------------------------
PROXY_URL="${PROXY_URL:-}"
CBM_VARIANT="${CBM_VARIANT:-}"          # 设为 ui 时安装带图谱可视化的版本

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 共享的 GitHub 下载/校验函数
if [ -f "$SCRIPT_DIR/lib_github.sh" ]; then
    # shellcheck disable=SC1091
    . "$SCRIPT_DIR/lib_github.sh"
fi

REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# 临时文件登记 + 退出清理 (uv 安装脚本等)
# shellcheck source=lib/tmp.sh
. "$SCRIPT_DIR/lib/tmp.sh"

# ---------------------------------------------------------------------------
# 小工具函数 (info/ok/warn/die 由 scripts/lib/log.sh 提供)
# ---------------------------------------------------------------------------
# shellcheck source=lib/log.sh
. "$SCRIPT_DIR/lib/log.sh"
# shellcheck source=lib/agents.sh
. "$SCRIPT_DIR/lib/agents.sh"

load_nvm() {
    export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
    if [ -s "$NVM_DIR/nvm.sh" ]; then
        \. "$NVM_DIR/nvm.sh"
    fi
    return 0
}


has_claude()   { _has_bin claude; }
has_codex()    { _has_bin codex; }
has_gemini()   { _has_bin gemini; }
has_opencode() { _has_bin opencode; }
has_grok()     { _has_bin grok; }
has_mimo()     { _has_bin mimo; }
has_zed()    { [ -x "$HOME/.local/bin/zed" ] || command -v zed >/dev/null 2>&1; }
has_code()   { command -v code >/dev/null 2>&1; }

require_npx() {
    load_nvm
    _has_bin npx || die "需要 Node/npx (请先运行 install_devtools.sh --node)"
}

# 各代理的 MCP 配置读写
# shellcheck source=lib/mcp_clients.sh
. "$SCRIPT_DIR/lib/mcp_clients.sh"

# ---------------------------------------------------------------------------
# 具体 MCP 服务器
# ---------------------------------------------------------------------------
# Filesystem MCP — 安全的文件操作 (需指定可访问目录)
install_filesystem_mcp() {
    info "=== 安装 filesystem MCP (文件系统访问) ==="
    local -a dirs=()
    local line
    if [ -n "${FILESYSTEM_DIRS:-}" ]; then
        read -ra dirs <<< "$FILESYSTEM_DIRS"
    elif [ -t 0 ]; then
        printf 'filesystem MCP 需要明确可访问目录（不再默认开放整个主目录）。\n'
        printf '请输入空格分隔的绝对路径，直接回车则取消: '
        IFS= read -r line || true
        if [ -n "$line" ]; then
            read -ra dirs <<< "$line"
        fi
    fi
    if [ "${#dirs[@]}" -eq 0 ]; then
        if $ALL_MODE; then
            warn "跳过 filesystem: 请设置 FILESYSTEM_DIRS (空格分隔的目录) 后重新运行 ./install.sh mcp filesystem"
            return 0
        fi
        die "安装 filesystem MCP 必须设置 FILESYSTEM_DIRS (空格分隔的目录)。不再默认开放 \$HOME 和 /tmp。"
    fi
    require_npx
    local cmd=(npx --prefer-offline -y @modelcontextprotocol/server-filesystem "${dirs[@]}")
    mcp_add_all filesystem "${cmd[@]}"
    ok "filesystem MCP 配置完成 (可访问: ${dirs[*]})"
}

# Git MCP — 读取/搜索/操作 Git 仓库 (官方 PyPI 包, 用 uvx 运行)
# 确保 uvx 可用 (官方独立安装器优先, 支持 uv self update)
ensure_uvx() {
    _has_bin uvx && return 0
    local tpl
    make_tmp tpl .sh
    if download_installer https://astral.sh/uv/install.sh "$tpl"; then
        info "安装 uv (官方独立安装器)..."
        if ! sh "$tpl" 2>&1 | tail -2; then
            warn "uv 官方安装脚本执行失败, 尝试其他方式"
        fi
        export PATH="$HOME/.local/bin:$PATH"
    else
        warn "官方安装脚本不可用, 回退包管理器/pip (无自更新)"
        if command -v brew >/dev/null 2>&1; then
            brew install uv 2>&1 | tail -2 || true
        elif command -v pip >/dev/null 2>&1 || command -v pip3 >/dev/null 2>&1; then
            (command -v pip >/dev/null 2>&1 && pip install --user uv 2>&1 | tail -2) || \
            (pip3 install --user uv 2>&1 | tail -2) || true
            export PATH="$HOME/.local/bin:$PATH"
        fi
    fi
    _has_bin uvx || die "无法安装 uvx, 请手动安装: pip install uv"
}

install_git_mcp() {
    info "=== 安装 git MCP (Git 仓库操作) ==="
    require_npx
    ensure_uvx
    info "预热 uvx 缓存..."
    uvx mcp-server-git --help >/dev/null 2>&1 || true
    local cmd=(uvx mcp-server-git)
    mcp_add_all git "${cmd[@]}"
    ok "git MCP 配置完成 (uvx mcp-server-git)"
}

# Memory MCP — 知识图谱持久记忆
install_memory_mcp() {
    info "=== 安装 memory MCP (持久记忆) ==="
    require_npx
    local cmd=(npx --prefer-offline -y @modelcontextprotocol/server-memory)
    mcp_add_all memory "${cmd[@]}"
    ok "memory MCP 配置完成"
}

# codebase-memory-mcp — 代码库知识图谱 (DeusData, 纯 C 静态二进制)
# 官方安装器会自动配置 claude/codex/zed/vscode 等; MiMo 需手动补
install_codebase_memory_mcp() {
    info "=== 安装 codebase-memory-mcp (代码知识图谱) ==="
    local bin="$HOME/.local/bin/codebase-memory-mcp"
    if [ -x "$bin" ]; then
        info "codebase-memory-mcp 已安装: $("$bin" --version 2>/dev/null | head -1)"
    else
        info "运行官方安装脚本 (自动配置已支持的 AI 代理)..."
        local args=""
        [ "$CBM_VARIANT" = "ui" ] && args="--ui"
        curl -fsSL https://raw.githubusercontent.com/DeusData/codebase-memory-mcp/main/install.sh \
            | bash -s -- $args
    fi
    [ -x "$bin" ] || die "codebase-memory-mcp 安装失败"

    # 官方安装器已配置 claude/codex; 这里统一确保三个工具都有 (幂等)
    mcp_add_all codebase-memory-mcp "$bin"
    ok "codebase-memory-mcp 配置完成 ($("$bin" --version 2>/dev/null | head -1))"
}

# Context7 MCP — 实时文档/代码示例检索 (Upstash 官方)
# 无需 API Key 即可用; 有 CONTEXT7_API_KEY 时限流更高
install_context7_mcp() {
    info "=== 安装 Context7 MCP (实时文档检索) ==="
    require_npx
    local cmd=(npx --prefer-offline -y @upstash/context7-mcp)
    mcp_add_all context7 "${cmd[@]}"
    ok "Context7 MCP 配置完成 (@upstash/context7-mcp)"
}

# CodeGraph MCP — 跨语言代码图谱 (42 工具 / 38 语言)
# 官方为全局安装: npm install -g @astudioplus/codegraph-mcp
# 引擎由 postinstall 从 GitHub release 下载, npm 11 默认拦截脚本 -> 需 --allow-scripts
install_codegraph_mcp() {
    info "=== 安装 CodeGraph MCP (跨语言代码图谱) ==="
    require_npx
    local bin
    bin="$(_resolve_codegraph_bin)" || bin=""
    if [ -z "$bin" ]; then
        info "全局安装 @astudioplus/codegraph-mcp (含引擎下载)..."
        npm install -g --allow-scripts=@astudioplus/codegraph-mcp \
            @astudioplus/codegraph-mcp 2>&1 | tail -3 || die "CodeGraph npm 安装失败"
        bin="$(_resolve_codegraph_bin)" || bin=""
    fi
    [ -n "$bin" ] || die "CodeGraph 安装失败 (npm 全局)"
    # 引擎缺失时先试官方补拉命令
    if ! "$bin" --help >/dev/null 2>&1; then
        info "引擎缺失, 用官方命令补拉..."
        npx --prefer-offline -y codegraph-mcp-fetch-engine 2>&1 | tail -3 || true
    fi
    # 官方补拉失败(如 GitHub CDN 不稳)时, 改用镜像下载并校验 SHA256
    if ! "$bin" --help >/dev/null 2>&1; then
        codegraph_fetch_engine_mirror || die "CodeGraph 引擎补拉失败"
    fi
    "$bin" --help >/dev/null 2>&1 || die "CodeGraph 引擎不可用"
    mcp_add_all codegraph "$bin"
    ok "CodeGraph MCP 配置完成 ($bin)"
}


# 定位 codegraph-mcp 可执行文件
_resolve_codegraph_bin() {
    if command -v codegraph-mcp >/dev/null 2>&1; then
        command -v codegraph-mcp; return 0
    fi
    local f
    for f in "$HOME"/.nvm/versions/node/*/bin/codegraph-mcp; do
        [ -x "$f" ] && { echo "$f"; return 0; }
    done
    return 1
}

# Serena MCP — 语义代码检索/编辑 (oraios 官方, PyPI serena-agent, uvx 运行)
# 按客户端传入对应 --context, 使 Serena 的工具集与提示词适配该代理
install_serena_mcp() {
    info "=== 安装 Serena MCP (语义代码检索/编辑) ==="
    require_npx
    ensure_uvx
    info "预热 uvx 缓存 (首次会下载依赖, 可能较慢)..."
    uvx --from serena-agent serena --help >/dev/null 2>&1 || true

    mcp_add_claude_stdio serena uvx --from serena-agent serena start-mcp-server \
        --context claude-code --project-from-cwd
    mcp_add_codex_stdio serena uvx --from serena-agent serena start-mcp-server \
        --context codex --project-from-cwd
    mcp_add_mimo_stdio serena uvx --from serena-agent serena start-mcp-server \
        --context agent --project-from-cwd
    mcp_add_gemini_stdio serena uvx --from serena-agent serena start-mcp-server \
        --context agent --project-from-cwd
    mcp_add_opencode_stdio serena uvx --from serena-agent serena start-mcp-server \
        --context agent --project-from-cwd
    mcp_add_grok_stdio serena uvx --from serena-agent serena start-mcp-server \
        --context agent --project-from-cwd
    mcp_add_zed_stdio serena uvx --from serena-agent serena start-mcp-server \
        --context ide --project-from-cwd
    mcp_add_vscode_stdio serena uvx --from serena-agent serena start-mcp-server \
        --context ide --project-from-cwd
    ok "Serena MCP 配置完成 (uvx --from serena-agent serena)"
}

# ---------------------------------------------------------------------------
# TUI 相关: 交互选择由 scripts/ui/tui_mcp.sh 提供, 本文件只负责安装
# ---------------------------------------------------------------------------
# MCP 组件定义 (供 --list 与调用方使用)
MCP_IDS_AVAILABLE=(filesystem git memory codebase-memory-mcp context7 codegraph serena)

# 一次查询取各客户端已配置服务的交集，不在两次调用之间缓存状态。
configured_mcps() {
    local -a configs=() probe=(codex mcp list)
    local ids="${MCP_IDS_AVAILABLE[*]}" cfg output name id matched='' found=false

    if has_codex; then
        found=true
        # 兼容仅通过旧版 nvm.sh 暴露的 Codex。
        command -v codex >/dev/null 2>&1 || load_nvm
        command -v timeout >/dev/null 2>&1 && probe=(timeout 5 "${probe[@]}")
        output=$("${probe[@]}" 2>/dev/null) || return 0
        while read -r name _; do
            [[ -n $name && " $ids " == *" $name "* ]] && matched+=" $name"
        done <<< "$output"
        ids=${matched# }
        [[ -n $ids ]] || return 0
    fi
    if has_grok; then
        found=true
        cfg="$HOME/.grok/config.toml"
        [[ -f $cfg && -r $cfg ]] || return 0
        matched=''
        while read -r name || [[ -n $name ]]; do
            if [[ $name =~ ^\[mcp_servers\.([a-zA-Z0-9_-]+)\]$ ]]; then
                id=${BASH_REMATCH[1]}
                [[ " $ids " == *" $id "* ]] && matched+=" $id"
            fi
        done < "$cfg"
        ids=${matched# }
        [[ -n $ids ]] || return 0
    fi

    # Claude 只检查用户级配置，避免混入当前项目的局部服务。
    has_claude && configs+=(claude "$HOME/.claude.json")
    has_gemini && configs+=(gemini "$HOME/.gemini/settings.json")
    if has_opencode; then
        cfg="$HOME/.config/opencode/opencode.json"
        [[ ! -f $cfg && -f ${cfg}c ]] && cfg+=c
        configs+=(opencode "$cfg")
    fi
    has_mimo && configs+=(mimo "${MIMO_CONFIG:-$HOME/.config/mimocode/mimocode.jsonc}")
    has_zed && configs+=(zed "$HOME/.config/zed/settings.json")
    has_code && configs+=(vscode "$HOME/.config/Code/User/mcp.json")
    if [[ ${#configs[@]} -gt 0 ]]; then
        mcp_config list "$ids" "${configs[@]}"
    elif $found; then
        printf '%s\n' "$ids"
    fi
}

tui_component_name() {
    case "$1" in
        filesystem)          echo "filesystem MCP (安全文件操作)" ;;
        git)                 echo "git MCP (Git 仓库操作)" ;;
        memory)              echo "memory MCP (持久记忆)" ;;
        codebase-memory-mcp) echo "codebase-memory MCP (代码知识图谱)" ;;
        context7)            echo "Context7 MCP (实时文档检索)" ;;
        codegraph)           echo "CodeGraph MCP (跨语言代码图谱)" ;;
        serena)              echo "Serena MCP (语义检索/编辑)" ;;
        *)                   echo "$1" ;;
    esac
}

# 交互选择委托给 MCP TUI; 选择结果经临时文件回填到 TUI_SELECTED
tui_select() {
    local tui="$SCRIPT_DIR/ui/tui_mcp.sh" result rc=0
    [ -f "$tui" ] || die "未找到 MCP TUI: $tui"
    result=$(mktemp)
    trap 'rm -f "$result"' EXIT
    TUI_RESULT_FILE="$result" MCP_SCRIPT="$0" bash "$tui" || rc=$?
    if [ "$rc" -eq 2 ]; then
        exit 1   # 终端不可用或列表读取失败, TUI 已打印原因
    fi
    TUI_SELECTED="$(tr '\n' ' ' < "$result")"
    rm -f "$result"
    trap - EXIT
    return 0
}

# ---------------------------------------------------------------------------
# 参数解析 / 主流程
# ---------------------------------------------------------------------------
# 确保 AI CLI 在 PATH 中 (nvm 环境 + 官方 MiMo 路径 + ~/.local/bin)
export PATH="$HOME/.grok/bin:$HOME/.mimocode/bin:$HOME/.local/bin:$PATH"

usage() {
    awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
    echo
    echo "可用 MCP 服务器:"
    echo "  filesystem           - 安全文件操作"
    echo "  git                  - Git 仓库操作"
    echo "  memory               - 知识图谱持久记忆"
    echo "  codebase-memory-mcp  - 代码库知识图谱 (158 语言, 子毫秒查询; 三选一)"
    echo "  context7             - 实时文档/代码示例检索 (Upstash)"
    echo "  codegraph            - 跨语言代码图谱 (42 工具 / 38 语言; 三选一)"
    echo "  serena               - 语义代码检索与编辑 (oraios; 三选一)"
    echo
    echo "环境变量:"
    echo "  FILESYSTEM_DIRS  filesystem 可访问目录 (空格分隔, 必填; 不再默认开放整个主目录)"
    echo "  CBM_VARIANT=ui   安装带图谱可视化的 codebase-memory-mcp"
    echo "  PROXY_URL        代理地址, 如 http://host:7890"
    echo
    echo "示例:"
    echo "  ./install.sh mcp"
    echo "  ./install.sh mcp --tui"
    echo "  ./install.sh mcp filesystem git memory codebase-memory-mcp"
    exit 0
}

list_mcps() {
    # shellcheck source=lib_node.sh
    . "$SCRIPT_DIR/lib_node.sh"
    load_node
    local id status configured
    configured=$(configured_mcps) || return 1
    printf '可用 MCP 服务器:\n'
    for id in "${MCP_IDS_AVAILABLE[@]}"; do
        if [[ " $configured " == *" $id "* ]]; then
            status="已配置"
        else
            status="未配置"
        fi
        printf '  %-22s %-4s ' "$id" "$status"
        tui_component_name "$id"
    done
    exit 0
}

TARGETS=()
TUI_MODE=false
ALL_MODE=false
HAS_ARGS=false
while [[ $# -gt 0 ]]; do
    HAS_ARGS=true
    case "$1" in
        --tui)       TUI_MODE=true; shift ;;
        --all)       ALL_MODE=true; shift ;;
        --list|-l)   list_mcps ;;
        -h|--help)   usage ;;
        *)
            case "$1" in
                filesystem|git|memory|codebase-memory-mcp|context7|codegraph|serena) TARGETS+=("$1"); shift ;;
                *) die "未知 MCP 服务器: $1 (可用: ${MCP_IDS_AVAILABLE[*]})" ;;
            esac
            ;;
    esac
done

# 无参数时只提供交互选择, 非交互调用须显式指定安装项。
if [ "$HAS_ARGS" = "false" ]; then
    if [ -t 1 ] && [ -t 0 ]; then
        TUI_MODE=true
    else
        die "当前不是交互式终端, 请指定 MCP 服务器或使用 --all (查看 --help)"
    fi
fi

if $ALL_MODE; then
    $TUI_MODE && die "--all 不能与 --tui 同时使用"
    TARGETS=("${MCP_IDS_AVAILABLE[@]}")
fi

if $TUI_MODE; then
    if tui_select; then
        if [ -n "$TUI_SELECTED" ]; then
            # shellcheck disable=SC2206
            TARGETS=($TUI_SELECTED)
            info "已选择 MCP:${TUI_SELECTED}"
        else
            info "TUI 未选择任何 MCP, 退出"
            exit 0
        fi
    else
        exit 0
    fi
fi

[ "${#TARGETS[@]}" -gt 0 ] || die "没有要安装的 MCP 服务器"
load_nvm

if [ -n "$PROXY_URL" ]; then
    export https_proxy="$PROXY_URL" http_proxy="$PROXY_URL"
    info "使用代理: $PROXY_URL"
fi

info "joe MCP 安装器开始 $(date)"
for t in "${TARGETS[@]}"; do
    case "$t" in
        filesystem)          install_filesystem_mcp ;;
        git)                 install_git_mcp ;;
        memory)              install_memory_mcp ;;
        codebase-memory-mcp) install_codebase_memory_mcp ;;
        context7)            install_context7_mcp ;;
        codegraph)           install_codegraph_mcp ;;
        serena)              install_serena_mcp ;;
    esac
done
ok "全部 MCP 服务器安装完成!"
printf '下一步: 将 %s/templates/AGENTS.md 和 CLAUDE.md 复制到项目根目录, 助手才会稳定使用这些 MCP。\n' "$REPO_ROOT"
printf '代码智能 MCP (codebase-memory-mcp / codegraph / serena) 三选一。装好后在项目里说「索引这个项目」。\n'
printf '重复运行 ./install.sh mcp <id> 会在命令或参数变化时更新已有配置。\n'
