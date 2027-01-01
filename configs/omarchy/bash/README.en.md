# Starship integration and Omarchy preset for Bash

Open the first item in Joe's main menu. Choose **3) Bash Starship** for your current Bash setup or **2) Bash Omarchy** for the full preset. You can also run these commands from the repository root.

```bash
./install.sh shell bash --starship                 # Keep personal preferences
./install.sh shell bash --starship --dry-run       # Preview changes
./install.sh shell bash --starship --configure-only # Offline with tools already installed
./install.sh shell bash
./install.sh shell bash --dry-run
./install.sh shell bash --configure-only
# Explicitly replace the login shell if desired; takes effect after logging in again:
./install.sh shell bash --set-default
```

Both profiles integrate Starship, fzf, fd, rg and zoxide. `--starship` deploys only `init.bash`, uses your existing `STARSHIP_CONFIG` or Starship defaults, and keeps your history and Readline settings. Omitting the flag also enables the Omarchy theme, history settings, `inputrc` and bash-completion. Switching profiles updates the same `.bashrc` block. The old theme and `inputrc` files can stay on disk.

The current login shell stays selected by default. Run `bash` to try it. `--configure-only` installs no software, uses no network and never changes the login shell. It cannot be combined with `--set-default`.

The installer supports apt (Mint/Ubuntu/Debian), pacman, dnf, and zypper, preferring installed tools and system packages. When Starship is unavailable in the system repository, it downloads the latest official stable Linux x86_64/aarch64 musl binary and verifies its SHA-256 against the same release's checksum file. Verification failure stops installation before changing Bash configuration. Configuration updates require Python 3.

Files are copied to `${XDG_CONFIG_HOME:-~/.config}/joe/bash/`. A single `joe Bash preset` block is added to `~/.bashrc`, preserving personal configuration and symlinks. Changed files get `.bak.<timestamp>` backups, keeping the latest five for each file. Repeated installation with identical content creates no extra backup. Open a new Bash session to load the preset; the installer does not reload the current session.

- `Ctrl+R` searches command history. `Ctrl+T` uses fd and fzf to insert a file path. `Alt+C` picks a directory to enter. Running `fzf` directly also lists files with fd.
- `frg 'TODO|FIXME' scripts` searches file contents in `scripts` with rg, then filters matches with fzf. Enter prints the selected path, line number and text. Omit the directory to search the current directory or run `frg` to enter the search term interactively.
- `z keyword` jumps to a frequent directory with zoxide. `zi` picks one with fzf. Ordinary `cd` is preserved.
- In Omarchy mode, Up/Down search history using the current input and Tab/Shift+Tab cycle completions. This mode sets `STARSHIP_CONFIG` to the preset's `starship.toml` to display the Git branch and status. A Nerd Font is recommended for its icons. Both profiles leave `~/.config/starship.toml` untouched.

File and content searches run on demand. They include hidden files, exclude `.git` and follow the tools' ignore rules. On Debian, Ubuntu and Mint, the `fd-find` package provides `fdfind`. The integration calls it directly and adds an `fd` alias if the name is free. With no fd, `rg --files` lists files. Existing `FZF_DEFAULT_COMMAND`, `FZF_CTRL_T_COMMAND`, `FZF_ALT_C_COMMAND` and `frg` take precedence.

`init.bash` runs only in interactive Bash, does not enable strict shell options, and initializes once per shell even when sourced repeatedly. It recognizes Arch and Mint fzf paths and tolerates older fzf versions without `--bash`. When existing Omarchy configuration has already defined the integration functions, it skips duplicate Starship/fzf/zoxide initialization. Missing tools are skipped.

The preset comes from this machine's **Omarchy 4.5.0-3 (2026-11-12)**. `inputrc` and `starship.toml` are unchanged copies of `/usr/share/omarchy/default/bash/inputrc` and `/usr/share/omarchy/config/starship.toml`. `init.bash` adapts Omarchy's `shell`/`init`, adding fd and rg search, cross-distribution paths and repeat-loading checks. It does not depend on `/usr/share/omarchy`, and excludes mise, Omarchy-specific commands, and personal SSH helpers.

To restore, remove the section from `# >>> joe Bash preset >>>` through `# <<< joe Bash preset <<<` in `~/.bashrc`, or restore its backup after checking for newer personal edits. Then remove `~/.config/joe/bash/` if desired. If `--set-default` was used, select the previous login shell again with a command such as `chsh -s "$(command -v zsh)"`.
