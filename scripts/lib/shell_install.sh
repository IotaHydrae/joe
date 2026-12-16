#!/usr/bin/env bash
# =============================================================================
# joe lib/shell_install — zsh / Oh My Zsh / 插件的安装与配置函数
# =============================================================================
# 由 install_shell.sh 加载，复用安装选项、路径和日志文件。
# =============================================================================

log() {
    local level="$1" color
    shift
    if ! $DRY_RUN; then
        printf '[%(%Y-%m-%d %H:%M:%S)T] [%s] %s\n' -1 "$level" "$*" >> "$LOG_FILE"
    fi
    case "$level" in
        INFO) color=34 ;;
        SUCCESS) color=32 ;;
        WARNING) color='1;33' ;;
        ERROR) color=31 ;;
    esac
    if [[ $level == ERROR || $level == WARNING ]]; then
        printf '\033[%sm[%s]\033[0m %s\n' "$color" "$level" "$*" >&2
    else
        printf '\033[%sm[%s]\033[0m %s\n' "$color" "$level" "$*"
    fi
}

# Use the shared distro helper with the installer's log format.
info() { log INFO "$@"; }
warn() { log WARNING "$@"; }

# Function to print help message
show_help() {
    cat << EOF
Usage: ./install.sh shell [OPTIONS]

Installs and configures zsh with Oh My Zsh, powerlevel10k, and other tools.

Options:
    -h, --help              Show this help message and exit
    -n, --dry-run           Preview without writing configuration, backups, or logs
    --configure-only       Optimize existing zsh config offline, without installing components
    --no-fonts              Skip font installation
    --no-config             Skip .config directory copying
    --no-p10k               Skip powerlevel10k configuration
    --no-fastfetch          Skip fastfetch installation and execution
    --no-default-plugins    Use only git in a new config; keep existing plugin choices
    --no-ghostty-ime        Skip the Ghostty AppImage input method (IME) fix
    --clean-backups         Clean up old backup files (keeps last $BACKUP_RETENTION)
    -u, --update            Update installed components instead of installing
EOF
}

# Parse command line arguments
parse_args() {
    local arg
    for arg in "$@"; do
        case "$arg" in
            -h|--help) SHOW_HELP=true ;;
            -n|--dry-run) DRY_RUN=true ;;
            --configure-only) CONFIGURE_ONLY=true ;;
            --no-fonts) NO_FONTS=true ;;
            --no-config) NO_CONFIG=true ;;
            --no-p10k) NO_P10K=true ;;
            --no-fastfetch) NO_FASTFETCH=true ;;
            --no-default-plugins) NO_DEFAULT_PLUGINS=true ;;
            --no-ghostty-ime) NO_GHOSTTY_IME=true ;;
            --clean-backups) CLEAN_BACKUPS=true ;;
            -u|--update) UPDATE_MODE=true ;;
            *)
                printf '[ERROR] Unknown option: %s\n' "$arg" >&2
                show_help >&2
                return 1
                ;;
        esac
    done
}

# Execute command or just log if dry run
run_cmd() {
    if $DRY_RUN; then
        log INFO "Dry run: Would execute: $*"
    else
        "$@"
    fi
}

# Check if a command exists
check_dependency() {
    if ! command -v "$1" &> /dev/null; then
        log ERROR "$1 is not installed. Please install $1 first."
        exit 1
    fi
}

check_system_prerequisites() {
    local home_avail
    if home_avail=$(df -BG -- "$HOME" 2>/dev/null | awk 'NR==2 {sub(/G$/, "", $4); print $4}') \
        && [[ $home_avail =~ ^[0-9]+$ && $home_avail -lt 5 ]]; then
        log WARNING "Low disk space: ${home_avail}GB available (recommend at least 5GB)"
    fi
    log INFO "Distribution: $(distro_pretty)"
}

# Copy files/directories with backup
copy_with_backup() {
    local src="$1"
    local dest="$2"

    local dest_dir=$(dirname "$dest")
    if [ ! -d "$dest_dir" ]; then
        log INFO "Creating directory $dest_dir"
        run_cmd mkdir -p "$dest_dir"
    fi

    if [ -e "$dest" ]; then
        local backup="${dest}.bak.$(date +%Y%m%d%H%M%S)"
        local n=0
        while [ -e "$backup" ]; do
            n=$((n + 1))
            backup="${dest}.bak.$(date +%Y%m%d%H%M%S).${n}"
        done
        log INFO "Backing up existing $dest to $backup"
        # Copy to the backup first; only remove the original once the backup exists,
        # so a failed backup never leaves the current config missing.
        run_cmd cp -r -- "$dest" "$backup"
        run_cmd rm -rf -- "$dest"
    fi

    log INFO "Copying $src to $dest"
    run_cmd cp -r -- "$src" "$dest"
}

# Clean up old backup files in a directory
clean_backups_in_dir() {
    local dir="$1"
    if [ -d "$dir" ]; then
        find "$dir" -mindepth 1 -maxdepth 1 \( -type f -o -type d -o -type l \) -name '*.bak.[0-9]*' -printf '%T+ %p\n' | sort -r | tail -n +$((BACKUP_RETENTION + 1)) | cut -d' ' -f2- | while read -r file; do
            log INFO "Removing old backup: $file"
            run_cmd rm -rf -- "$file"
        done
    fi
}

# Clean up old backup files
clean_backups() {
    log INFO "Cleaning up old backup files (keeping last $BACKUP_RETENTION)..."

    clean_backups_in_dir ~/.config
    clean_backups_in_dir ~/.local/share/fonts

    log SUCCESS "Backup cleanup complete"
}

# Clone git repo if not exists
git_clone_shallow() {
    local repo_url="$1"
    local target_dir="$2"
    local name="$3"

    if [ ! -d "$target_dir" ]; then
        log INFO "Installing $name..."
        run_cmd git clone --depth=1 "$repo_url" "$target_dir"
    elif [ ! -d "$target_dir/.git" ]; then
        log WARNING "$target_dir exists but is not a git repository; remove it to reinstall $name"
    else
        log INFO "$name is already installed"
    fi
}

install_omz() {
    # A direct clone leaves all changes to .zshrc and the login shell to this installer.
    local repo_url=https://github.com/ohmyzsh/ohmyzsh.git
    if ! git_clone_shallow "$repo_url" "$OMZ_INSTALL_DIR" "Oh My Zsh"; then
        log ERROR "Cloning Oh My Zsh failed. Check access to $repo_url and re-run this script."
        return 1
    fi
    if ! $DRY_RUN && [[ ! -f "$OMZ_INSTALL_DIR/oh-my-zsh.sh" ]]; then
        log ERROR "Oh My Zsh is incomplete at $OMZ_INSTALL_DIR. Repair it before re-running this script."
        return 1
    fi
}

# Install optional widgets only; the shared template controls their load order.
install_zsh_plugin() {
    local repo_url="$1" target_dir="$2" plugin="$3"
    if [ -d "$OMZ_INSTALL_DIR/plugins/$plugin" ] || [ -d "$OMZ_INSTALL_DIR/custom/plugins/$plugin" ]; then
        log INFO "$plugin is already provided by Oh My Zsh"
        return 0
    fi
    git_clone_shallow "$repo_url" "$target_dir" "$plugin"
}

# Keep installer messages level-prefixed while the helper also works standalone.
apply_zsh_configuration() {
    local result line
    result=$(configure_zshrc "$SCRIPT_DIR/templates/zshrc.zsh" "$BACKUP_RETENTION") || return 1
    while IFS= read -r line; do
        [[ -z $line ]] || log INFO "$line"
    done <<< "$result"
}

# Update git repo
git_update_repo() {
    local repo_dir="$1"
    local name="$2"
    shift 2
    local -a extra_cmd=("$@")

    if [ -d "$repo_dir" ]; then
        log INFO "Updating $name..."
        run_cmd git -C "$repo_dir" pull || true
        if [ ${#extra_cmd[@]} -gt 0 ]; then
            run_cmd "${extra_cmd[@]}" || true
        fi
    fi
}

# Update installed components
update_components() {
    log INFO "Updating installed components..."

    git_update_repo "$OMZ_INSTALL_DIR" "Oh My Zsh"
    if ! $NO_P10K; then
        git_update_repo "$PL10K_INSTALL_DIR" "powerlevel10k"
    fi
    git_update_repo "$ZSH_AUTOSUGGESTIONS_DIR" "zsh-autosuggestions"
    git_update_repo "$ZSH_SYNTAX_HIGHLIGHTING_DIR" "zsh-syntax-highlighting"
    git_update_repo "$FZF_INSTALL_DIR" fzf bash "$FZF_INSTALL_DIR/install" --bin

    log SUCCESS "Components update complete"
}

# ── Ghostty AppImage input method (IME) fix ─────────────────────────────────
#
# The official Ghostty AppImage bundles its own GTK (4.20 at the time of
# writing) but ships no GTK input method modules, while its AppRun keeps
# GTK_PATH confined to the AppImage itself. The bundled GTK therefore finds no
# libim-*.so, logs
#
#     warning(glib): WARNING: Gtk: No IM module matching GTK_IM_MODULE=ibus found
#
# and opens a window that cannot be typed into with an IME (no Chinese input),
# even though every other application on the host works.
#
# The AppImage runtime (uruntime) exports every entry of an optional
# "<AppImage>.env" file that sits next to the AppImage, before AppRun runs.
# Pointing GTK_PATH at a directory that only exposes the host's GTK4 immodules
# lets the bundled GTK load the host's ibus/fcitx5 module again. GTK searches
# both "<GTK_PATH>/immodules" and "<GTK_PATH>/<binary version>/immodules"; the
# first layout is used here.
#
# Everything below is idempotent: re-running only refreshes the symlinks and
# the .env file.

# Locate the Ghostty AppImage, honoring an explicit $GHOSTTY_APPIMAGE override.
find_ghostty_appimage() {
    local candidate
    for candidate in "${GHOSTTY_APPIMAGE:-}" \
                     ~/.local/bin/Ghostty.AppImage \
                     ~/.local/bin/*[Gg]hostty*.AppImage \
                     ~/Applications/*[Gg]hostty*.AppImage; do
        if [ -n "$candidate" ] && [ -f "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

# Locate the host GTK4 input method modules (ibus-gtk4, fcitx5-frontend-gtk4).
find_gtk4_immodule_dir() {
    local dir
    for dir in /usr/lib/*/gtk-4.0/4.0.0/immodules \
               /usr/lib64/gtk-4.0/4.0.0/immodules \
               /usr/lib/gtk-4.0/4.0.0/immodules; do
        if compgen -G "$dir/libim-*.so" > /dev/null; then
            printf '%s\n' "$dir"
            return 0
        fi
    done
    return 1
}

# Let the Ghostty AppImage use the host's GTK input method modules.
fix_ghostty_appimage_ime() {
    if $NO_GHOSTTY_IME; then
        log INFO "Skipping the Ghostty AppImage input method fix (--no-ghostty-ime)"
        return 0
    fi

    local appimage
    if ! appimage=$(find_ghostty_appimage); then
        log INFO "No Ghostty AppImage found in ~/.local/bin or ~/Applications; skipping the input method fix"
        return 0
    fi

    local immodule_src
    if ! immodule_src=$(find_gtk4_immodule_dir); then
        log WARNING "No GTK4 input method modules on this host (install ibus-gtk4 or fcitx5-frontend-gtk4); skipping the Ghostty input method fix"
        return 0
    fi

    log INFO "Configuring $appimage to use the host input method modules..."
    local immodule_dir="$GHOSTTY_IMMODULE_DIR/immodules"
    run_cmd mkdir -p "$immodule_dir"

    # Symlink instead of copying, so the modules keep matching the host packages.
    local module
    for module in "$immodule_src"/libim-*.so; do
        if [ -e "$module" ]; then
            run_cmd ln -sfn "$module" "$immodule_dir/$(basename "$module")"
        fi
    done

    # Drop links whose target is gone (e.g. after uninstalling an IM frontend).
    local link
    for link in "$immodule_dir"/libim-*.so; do
        if [ -L "$link" ] && [ ! -e "$link" ]; then
            log WARNING "Removing stale input method link $(basename "$link")"
            run_cmd rm -f -- "$link"
        fi
    done

    local env_file="${appimage}.env"
    local gtk_path_line="GTK_PATH=$GHOSTTY_IMMODULE_DIR"

    if [ -f "$env_file" ] && grep -qxF "$gtk_path_line" "$env_file"; then
        log INFO "$env_file already points GTK_PATH at the input method modules"
    elif $DRY_RUN; then
        log INFO "Dry run: Would write '$gtk_path_line' to $env_file"
    else
        # Keep any unrelated entries the file may hold, replace the GTK_PATH one.
        local merged
        merged=$(mktemp)
        if [ -f "$env_file" ]; then
            grep -v '^GTK_PATH=' -- "$env_file" > "$merged" || true
        fi
        printf '%s\n' "$gtk_path_line" >> "$merged"
        chmod 644 "$merged"
        mv -- "$merged" "$env_file"
        log INFO "Wrote '$gtk_path_line' to $env_file"
    fi

    log SUCCESS "Ghostty AppImage input method fix applied (restart Ghostty for it to take effect)"
}
