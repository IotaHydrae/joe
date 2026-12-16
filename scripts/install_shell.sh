#!/bin/bash
set -euo pipefail

# Resolve repository assets independently of the caller's working directory.
if [[ ! -f "${BASH_SOURCE[0]:-}" ]]; then
    printf '%s\n' 'ERROR: Run ./install.sh shell from the repository (or use the install.sh bootstrap).' >&2
    exit 1
fi
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"

OMZ_INSTALL_DIR="$HOME/.oh-my-zsh"
PL10K_INSTALL_DIR="$HOME/.powerlevel10k"
ZSH_AUTOSUGGESTIONS_DIR="$HOME/.zsh-autosuggestions"
ZSH_SYNTAX_HIGHLIGHTING_DIR="$HOME/.zsh-syntax-highlighting"
FZF_INSTALL_DIR="$HOME/.fzf"
GHOSTTY_IMMODULE_DIR="$HOME/.local/share/ghostty-appimage/gtk-immodules"
LOG_FILE="$SCRIPT_DIR/install.log"
BACKUP_RETENTION=5

# Command line flags
DRY_RUN=false
NO_FONTS=false
NO_CONFIG=false
NO_P10K=false
NO_FASTFETCH=false
NO_DEFAULT_PLUGINS=false
NO_GHOSTTY_IME=false
CLEAN_BACKUPS=false
UPDATE_MODE=false
SHOW_HELP=false
CONFIGURE_ONLY=false

# shellcheck source=lib/zsh.sh
. "$SCRIPT_DIR/scripts/lib/zsh.sh"
# shellcheck source=lib/shell_install.sh
. "$SCRIPT_DIR/scripts/lib/shell_install.sh"

install_shell_config_assets() {
    local item
    if ! $NO_P10K && [[ -f "$SCRIPT_DIR/.p10k.zsh" && ! -f "$HOME/.p10k.zsh" ]]; then
        log INFO "Copying powerlevel10k configuration"
        run_cmd cp "$SCRIPT_DIR/.p10k.zsh" "$HOME/.p10k.zsh"
    fi

    if ! $NO_CONFIG && [[ -d "$SCRIPT_DIR/.config" ]]; then
        log INFO "Processing .config directory"
        # shellcheck source=lib_ghostty.sh
        . "$SCRIPT_DIR/scripts/lib_ghostty.sh"
        for item in "$SCRIPT_DIR"/.config/*; do
            [[ -e "$item" ]] || continue
            if [[ ${item##*/} == fontconfig ]]; then
                log INFO "Configuring explicit Fixedsys font priority"
                run_cmd ghostty_install_fontconfig
                if ! command -v fc-cache >/dev/null; then
                    log WARNING "fc-cache not found; run fc-cache -f after installing fontconfig"
                fi
            else
                copy_with_backup "$item" "$HOME/.config/${item##*/}"
            fi
        done
    fi

    if ! $NO_FONTS && [[ -d "$SCRIPT_DIR/fonts" ]]; then
        log INFO "Installing fonts"
        local fonts_dest="$HOME/.local/share/fonts"
        run_cmd mkdir -p "$fonts_dest"
        for item in "$SCRIPT_DIR"/fonts/*; do
            [[ -f "$item" ]] || continue
            copy_with_backup "$item" "$fonts_dest/${item##*/}"
        done
        if command -v fc-cache >/dev/null; then
            run_cmd fc-cache -fv
        else
            log WARNING "fc-cache not found, skipping font cache update"
        fi
    fi
}

check_install_dependencies() {
    check_dependency git
    check_dependency curl
    if ! command -v python3 >/dev/null; then
        run_cmd install_sys_pkg python3
        $DRY_RUN || check_dependency python3
    fi
}

install_shell_components() {
    if ! command -v zsh >/dev/null; then
        run_cmd install_sys_pkg zsh
        $DRY_RUN || check_dependency zsh
    fi
    install_omz

    if ! $NO_P10K; then
        git_clone_shallow https://github.com/romkatv/powerlevel10k.git "$PL10K_INSTALL_DIR" powerlevel10k
    fi
    git_clone_shallow https://github.com/junegunn/fzf.git "$FZF_INSTALL_DIR" fzf
    if [[ ! -f "$FZF_INSTALL_DIR/bin/fzf" ]]; then
        run_cmd bash "$FZF_INSTALL_DIR/install" --bin
    fi
    install_zsh_plugin https://github.com/zsh-users/zsh-autosuggestions "$ZSH_AUTOSUGGESTIONS_DIR" zsh-autosuggestions
    install_zsh_plugin https://github.com/zsh-users/zsh-syntax-highlighting.git "$ZSH_SYNTAX_HIGHLIGHTING_DIR" zsh-syntax-highlighting

    if ! $NO_FASTFETCH && ! command -v fastfetch >/dev/null; then
        run_cmd install_sys_pkg fastfetch || log WARNING "Could not install fastfetch"
    fi
}

main() {
    parse_args "$@"
    if $SHOW_HELP; then
        show_help
        return
    fi
    if $CONFIGURE_ONLY && { $UPDATE_MODE || $CLEAN_BACKUPS; }; then
        printf '%s\n' '[ERROR] --configure-only cannot be combined with --update or --clean-backups' >&2
        return 1
    fi

    if $DRY_RUN; then
        log INFO "Dry run mode enabled - no changes will be made"
    else
        printf '=== Installation started at %s ===\n' "$(date)" > "$LOG_FILE"
    fi

    if $CONFIGURE_ONLY; then
        log INFO "Configuring zsh without installing components"
        apply_zsh_configuration
        return
    fi
    if $CLEAN_BACKUPS; then
        clean_backups
        return
    fi
    if $UPDATE_MODE; then
        update_components
        return
    fi

    # shellcheck source=lib/distro.sh
    . "$SCRIPT_DIR/scripts/lib/distro.sh"
    log INFO "Starting zsh installation"
    check_system_prerequisites
    check_install_dependencies
    install_shell_config_assets
    install_shell_components

    if ! $NO_GHOSTTY_IME; then
        fix_ghostty_appimage_ime
    fi
    if $DRY_RUN && ! command -v python3 >/dev/null; then
        log INFO 'Dry run: Would validate and update ~/.zshrc after installing python3'
    else
        apply_zsh_configuration
    fi

    local zsh_path
    if zsh_path=$(command -v zsh) && [[ ${SHELL:-} != "$zsh_path" ]]; then
        log INFO "Changing default shell to zsh"
        run_cmd sudo chsh "$(id -un)" -s "$zsh_path"
    fi

    if $DRY_RUN; then
        log SUCCESS "Installation preview complete"
    else
        log SUCCESS "Installation complete. Open a new terminal to use the configuration"
    fi
    if ! $NO_FASTFETCH && command -v fastfetch >/dev/null; then
        run_cmd fastfetch
    fi
}

main "$@"
