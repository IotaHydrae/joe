#!/usr/bin/env bash
# =============================================================================
# joe quick-start — 新机器一键部署 (旧名 bootstrap)
# =============================================================================
# 把"准备仓库 → 配 shell → 装开发工具 → 配 MCP → 装技能 → 体检"串成一条命令。
#
# 用法:
#   ./install.sh quick-start                     # 交互模式: 各阶段进入 TUI, 不预选任何项
#   ./install.sh quick-start --yes               # 非交互: 全部安装 (适合脚本/CI)
#   ./install.sh quick-start --only shell,devtools  # 只跑指定阶段
#   ./install.sh quick-start --skip shell        # 跳过指定阶段
#   ./install.sh quick-start --dir ~/joe         # 指定克隆目录
#
# 阶段: shell | devtools | mcp | skills | doctor   (默认全部)
#   shell    直接执行 install_shell.sh (无勾选项, --yes 时也不加 --all)
#   其余三个阶段 --yes 时传 --all; doctor 只报告, 失败不计入阶段失败
#   skills 和 doctor 以调用时的目录为项目。在主目录或 / 启动时跳过技能安装。
#
# 环境变量:
#   JOE_DIR    克隆/使用目录 (默认 ~/.joe, 与一行安装的引导目录一致)
#   JOE_REPO   git 地址 (默认 SSH, 失败自动回退 HTTPS)
#   PROXY_URL  代理, 如 http://host:7890
#
# 也可直接管道运行(此时会先克隆到自己):
#   curl -fsSL <raw-url>/install.sh | bash -s -- quick-start
#   ./install.sh bootstrap ... 仍然可用, 映射到 quick-start
# =============================================================================

set -uo pipefail

if [ -z "${LC_ALL:-}" ]; then
    for _loc in C.UTF-8 C.utf8 en_US.UTF-8; do
        if locale -a 2>/dev/null | grep -qix "$_loc"; then export LC_ALL="$_loc"; break; fi
    done
    unset _loc
fi

# ---- 参数 ----
ASSUME_YES=false
PROJECT_DIR="$PWD"
ONLY=""
SKIP=""
JOE_DIR="${JOE_DIR:-$HOME/.joe}"
JOE_REPO="${JOE_REPO:-git@github.com:IotaHydrae/joe.git}"
JOE_REPO_HTTPS="https://github.com/IotaHydrae/joe.git"

while [ "$#" -gt 0 ]; do
    case "$1" in
        --only|--skip|--dir|--repo)
            if [[ -z ${2:-} || $2 == -* ]]; then
                printf '错误: %s 需要参数\n' "$1" >&2
                exit 2
            fi ;;
    esac
    case "$1" in
        --yes|-y)   ASSUME_YES=true; shift ;;
        --only)     ONLY="${2:-}"; shift 2 ;;
        --skip)     SKIP="${2:-}"; shift 2 ;;
        --dir)      JOE_DIR="${2:-}"; shift 2 ;;
        --repo)     JOE_REPO="${2:-}"; shift 2 ;;
        -h|--help)  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"; exit 0 ;;
        *) echo "未知选项: $1" >&2; exit 2 ;;
    esac
done

# 颜色包装由 scripts/lib/log.sh 提供; step/die 用箭头风格, 覆盖默认 die
_QS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/log.sh
. "$_QS_DIR/../lib/log.sh"
step() { printf '\n%s %s\n' "$(c_b '▶')" "$(c_b "$1")"; }
die()  { printf '%s %s\n' "$(c_r '✗')" "$*" >&2; exit 1; }

# 阶段名拼错时 want() 会让所有阶段都被跳过, 必须显式拒绝
ALL_STAGES="shell devtools mcp skills doctor"
validate_stage_list() {
    local list="$1" flag="$2" stage
    local IFS=,
    [ -n "$list" ] || return 0
    for stage in $list; do
        case " $ALL_STAGES " in
            *" $stage "*) ;;
            *) die "$flag 未知阶段: $stage (可用: ${ALL_STAGES// /,})" ;;
        esac
    done
}
validate_stage_list "$ONLY" --only
validate_stage_list "$SKIP" --skip

# 非交互时各阶段的 TUI 与确认都无法进行, 直接拒绝而不是无提示地开装
if ! $ASSUME_YES && [ ! -t 0 ]; then
    die "非交互环境无法逐阶段确认; 请显式使用 --yes (必要时配合 --only/--skip)"
fi

want() {
    local s="$1"
    if [ -n "$ONLY" ]; then
        case ",$ONLY," in *",$s,"*) ;; *) return 1 ;; esac
    fi
    if [ -n "$SKIP" ]; then
        case ",$SKIP," in *",$s,"*) return 1 ;; esac
    fi
    return 0
}

printf '%s\n' "$(c_b 'joe quick-start — 开发环境一键部署')"

if want skills && [[ $PROJECT_DIR -ef $HOME || $PROJECT_DIR -ef / ]]; then
    warn "当前目录是主目录或根目录，跳过项目技能。请在项目内运行 quick-start 或使用 skills --project <目录>。"
    SKIP="${SKIP:+$SKIP,}skills"
fi

# ---------------------------------------------------------------------------
# 1. 前置依赖 (git / curl)
# ---------------------------------------------------------------------------
step "检查前置依赖"
PKG=""
command -v dnf     >/dev/null 2>&1 && PKG=dnf
[ -z "$PKG" ] && command -v apt-get >/dev/null 2>&1 && PKG=apt
[ -z "$PKG" ] && command -v pacman  >/dev/null 2>&1 && PKG=pacman
[ -z "$PKG" ] && command -v zypper  >/dev/null 2>&1 && PKG=zypper

need_install=()
command -v git  >/dev/null 2>&1 || need_install+=(git)
command -v curl >/dev/null 2>&1 || need_install+=(curl)

if [ "${#need_install[@]}" -gt 0 ]; then
    printf '  缺少: %s\n' "${need_install[*]}"
    [ -z "$PKG" ] && die "无法自动安装(未知包管理器), 请手动安装: ${need_install[*]}"
    if $ASSUME_YES; then
        case "$PKG" in
            dnf)     sudo dnf install -y "${need_install[@]}" ;;
            apt)     sudo apt-get update -qq && sudo apt-get install -y "${need_install[@]}" ;;
            pacman)  sudo pacman -S --needed --noconfirm "${need_install[@]}" ;;
            zypper)  sudo zypper install -y "${need_install[@]}" ;;
        esac || die "依赖安装失败"
    else
        printf '  请手动安装: sudo %s install %s\n' "$PKG" "${need_install[*]}"
        die "缺少必要依赖"
    fi
fi
printf '  %s git %s / curl %s\n' "$(c_g '✓')" "$(git --version 2>/dev/null | awk '{print $3}')" "$(curl --version 2>/dev/null | head -1 | awk '{print $2}')"

# ---------------------------------------------------------------------------
# 2. 定位或克隆 joe
# ---------------------------------------------------------------------------
step "准备 joe 仓库"

# 从脚本自身位置向上找仓库根: 本文件在 scripts/commands/, 旧版 bootstrap.sh 在
# scripts/。写死 ../.. 会在目录调整时静默失效并改为克隆仓库。
SELF="${BASH_SOURCE[0]:-}"
SRC_DIR=""
if [ -n "$SELF" ] && [ -f "$SELF" ]; then
    dir="$(cd "$(dirname "$SELF")" && pwd)"
    while [ "$dir" != "/" ]; do
        if [ -f "$dir/install.sh" ]; then
            SRC_DIR="$dir"
            break
        fi
        dir="$(dirname "$dir")"
    done
fi

if [ -n "$SRC_DIR" ]; then
    JOE_DIR="$SRC_DIR"
    printf '  %s 已在仓库内: %s\n' "$(c_g '✓')" "$JOE_DIR"
elif [ -f "$JOE_DIR/install.sh" ]; then
    printf '  %s 复用已有仓库: %s\n' "$(c_g '✓')" "$JOE_DIR"
    git -C "$JOE_DIR" pull --ff-only 2>/dev/null | tail -1 || true
else
    mkdir -p "$(dirname "$JOE_DIR")"
    printf '  克隆 %s\n' "$JOE_REPO"
    printf '  → %s\n' "$JOE_DIR"
    if ! git clone --depth 1 "$JOE_REPO" "$JOE_DIR" 2>/dev/null; then
        printf '  %s SSH 克隆失败, 回退 HTTPS\n' "$(c_y '!')"
        git clone --depth 1 "$JOE_REPO_HTTPS" "$JOE_DIR" || die "克隆失败, 请检查网络/代理"
    fi
    printf '  %s 已克隆\n' "$(c_g '✓')"
fi

cd "$JOE_DIR" || die "无法进入 $JOE_DIR"

# 代理
if [ -n "${PROXY_URL:-}" ]; then
    export https_proxy="$PROXY_URL" http_proxy="$PROXY_URL"
    printf '  %s 使用代理 %s\n' "$(c_g '✓')" "$PROXY_URL"
fi

# 统一环境 PATH (nvm / pyenv / mimo / 用户 bin)
# shellcheck source=lib_node.sh
. "$JOE_DIR/scripts/lib_node.sh"
load_node
export PYENV_ROOT="${PYENV_ROOT:-$HOME/.pyenv}"
export PATH="$HOME/.mimocode/bin:$HOME/.local/bin:$PYENV_ROOT/bin:$PYENV_ROOT/shims:$PATH"

# ---------------------------------------------------------------------------
# 3. 依次执行各阶段
# ---------------------------------------------------------------------------
FAILED_STAGES=()

# 计算总阶段数
TOTAL_STAGES=0
for stage in $ALL_STAGES; do
    if want "$stage"; then
        TOTAL_STAGES=$((TOTAL_STAGES + 1))
    fi
done

# 0 阶段时不能继续: 否则会打印"全部阶段完成 ✓"并退出 0
[ "$TOTAL_STAGES" -gt 0 ] || die "没有要执行的阶段 (检查 --only/--skip)"

CURRENT_STAGE=0

# run_stage <阶段键> <显示名> <脚本> [脚本参数...]
run_stage() {
    local stage="$1" label="$2" script="$3"
    shift 3
    want "$stage" || return 0
    CURRENT_STAGE=$((CURRENT_STAGE + 1))
    step "[$CURRENT_STAGE/$TOTAL_STAGES] $label"
    if [ ! -f "$script" ]; then
        printf '  %s %s: 脚本不存在 %s\n' "$(c_y '!')" "$label" "$script"
        FAILED_STAGES+=("$label")
        return 0
    fi

    local rc=0
    if $ASSUME_YES; then
        case "$stage" in
            devtools|mcp|skills) set -- --all "$@" ;;
        esac
        bash "$script" "$@" < /dev/null || rc=$?
    else
        bash "$script" "$@" || rc=$?
    fi

    if [ "$rc" -eq 0 ]; then
        printf '  %s %s 完成\n' "$(c_g '✓')" "$label"
    else
        printf '  %s %s 失败\n' "$(c_r '✗')" "$label"
        FAILED_STAGES+=("$label")
    fi
}

run_stage shell     "终端美化 (zsh/OMZ)" ./scripts/install_shell.sh
run_stage devtools  "开发工具"           ./scripts/install_devtools.sh
run_stage mcp       "MCP 服务器"         ./scripts/install_mcp_servers.sh
run_stage skills    "代理技能"           ./scripts/install_skills.sh --project "$PROJECT_DIR"

# ---------------------------------------------------------------------------
# 4. 体检
# ---------------------------------------------------------------------------
if want doctor; then
    CURRENT_STAGE=$((CURRENT_STAGE + 1))
    step "[$CURRENT_STAGE/$TOTAL_STAGES] 环境体检"
    if [ -f ./scripts/doctor.sh ]; then
        bash ./scripts/doctor.sh --project "$PROJECT_DIR" || true
    else
        printf '  %s scripts/doctor.sh 不存在\n' "$(c_y '!')"
    fi
fi

# ---------------------------------------------------------------------------
# 汇总
# ---------------------------------------------------------------------------
printf '\n%s\n' "$(c_b '── quick-start 完成 ──')"
if [ "${#FAILED_STAGES[@]}" -gt 0 ]; then
    printf '%s\n' "$(c_r '有阶段失败:')"
    for s in "${FAILED_STAGES[@]}"; do printf '  • %s\n' "$s"; done
    printf '\n可重新单独执行对应脚本重试。\n'
    exit 1
fi
printf '%s\n' "$(c_g '全部阶段完成 ✓')"
printf '新开一个终端 (或 source ~/.zshrc) 使环境变量生效。\n'
