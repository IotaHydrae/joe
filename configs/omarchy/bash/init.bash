# Bash integrations. The --starship profile skips Omarchy's shell preferences.
# Sourced by ~/.bashrc; do not enable strict options in the caller's shell.
[[ $- == *i* ]] || return 0
[[ ${JOE_BASH_INIT_LOADED:-} == 1 ]] && return 0
JOE_BASH_INIT_LOADED=1

_joe_bash_omarchy() {
    local script

    shopt -s histappend
    HISTCONTROL=ignoreboth
    HISTSIZE=32768
    HISTFILESIZE="$HISTSIZE"

    if [[ ! ${BASH_COMPLETION_VERSINFO+x} ]] \
        && ! declare -F _init_completion >/dev/null \
        && ! declare -F _comp_initialize >/dev/null; then
        for script in /usr/share/bash-completion/bash_completion /etc/bash_completion; do
            if [[ -r $script ]]; then
                # shellcheck disable=SC1090
                source "$script"
                break
            fi
        done
    fi

    [[ ! -r $config_dir/inputrc ]] || bind -f "$config_dir/inputrc"
}

_joe_bash_fzf() {
    local fd_cmd='' files='' script generated

    # fzf runs these commands in a child shell, so use the binary name even on Debian.
    if type -P fd >/dev/null; then
        fd_cmd=fd
    elif type -P fdfind >/dev/null; then
        fd_cmd=fdfind
        command -v fd >/dev/null 2>&1 || alias fd=fdfind
    fi
    if [[ -n $fd_cmd ]]; then
        files="$fd_cmd --type f --hidden --exclude .git --color never"
        [[ -v FZF_ALT_C_COMMAND ]] || export FZF_ALT_C_COMMAND="$fd_cmd --type d --hidden --exclude .git --color never"
    elif command -v rg >/dev/null 2>&1; then
        files='rg --files --hidden --glob "!.git"'
    fi
    if [[ -n $files ]]; then
        [[ -v FZF_DEFAULT_COMMAND ]] || export FZF_DEFAULT_COMMAND="$files"
        [[ -v FZF_CTRL_T_COMMAND ]] || export FZF_CTRL_T_COMMAND="$files"
    fi

    if command -v rg >/dev/null 2>&1 && ! command -v frg >/dev/null 2>&1; then
        function frg {
            local pattern="${1:-}"
            if [[ -z $pattern ]]; then
                read -er -p 'rg> ' pattern || return 1
                [[ -n $pattern ]] || return 1
            fi
            rg --smart-case --line-number --with-filename --no-heading --color=always \
                --hidden --glob '!.git' -- "$pattern" "${2:-.}" |
                fzf --ansi --no-sort --exit-0 --prompt='rg> '
        }
    fi

    declare -F fzf-file-widget >/dev/null && return 0
    for script in /usr/share/fzf/key-bindings.bash /usr/share/doc/fzf/examples/key-bindings.bash \
        "$HOME/.fzf/shell/key-bindings.bash"; do
        if [[ -r $script ]]; then
            # shellcheck disable=SC1090
            source "$script"
            return 0
        fi
    done
    if generated=$(fzf --bash 2>/dev/null); then
        # fzf emits its own Bash integration; older distro versions lack --bash.
        eval "$generated"
    fi
}

_joe_bash_init() {
    local config_dir="${BASH_SOURCE[0]%/*}" generated

    # The verified Starship fallback and Joe's Zsh fzf installation may live here.
    if [[ :$PATH: != *:"$HOME/.local/bin":* ]]; then
        export PATH="$HOME/.local/bin:$PATH"
    fi
    if [[ -x $HOME/.fzf/bin/fzf && :$PATH: != *:"$HOME/.fzf/bin":* ]]; then
        export PATH="$PATH:$HOME/.fzf/bin"
    fi

    [[ $1 == --starship ]] || _joe_bash_omarchy
    if command -v fzf >/dev/null 2>&1; then
        _joe_bash_fzf
    fi

    if [[ ${TERM:-} != dumb ]] && command -v starship >/dev/null 2>&1; then
        [[ $1 == --starship ]] || export STARSHIP_CONFIG="$config_dir/starship.toml"
        if ! declare -F starship_precmd >/dev/null; then
            if generated=$(starship init bash --print-full-init); then
                eval "$generated"
            fi
        fi
    fi

    # Keep this hook last, as recommended by zoxide. Preserve the ordinary cd command.
    if command -v zoxide >/dev/null 2>&1 && ! declare -F __zoxide_hook >/dev/null; then
        if generated=$(zoxide init bash); then
            eval "$generated"
        fi
    fi
}

_joe_bash_init "${1:-}"
unset -f _joe_bash_init _joe_bash_omarchy _joe_bash_fzf
