# Joe

> [中文](README.md) | **English**

Automated development environment setup: Shell configuration (Zsh / Bash), development tools installation, and AI coding assistant integration.

## Quick Start

### One-line Installation
```bash
curl -fsSL https://raw.githubusercontent.com/IotaHydrae/joe/main/install.sh | bash
```

Clones to `~/.joe` and opens a menu to select components.

### Local Installation
```bash
git clone https://github.com/IotaHydrae/joe.git
cd joe
./install.sh
```

## Main Features

### 1. Shell Configuration (Zsh / Bash)

Main menu item 1 opens a submenu to choose Zsh or Bash. Use `b` to return; installation leaves the submenu open.

Zsh retains its existing installation and configuration:

- **zsh** + **Oh My Zsh** automatic installation and configuration
- **powerlevel10k** theme (elegant command-line prompt)
- **Common plugins**: auto-completion, syntax highlighting, fzf fuzzy search, etc.
- **Auto-backup**: backs up original config before changes, keeps last 5

`shell zsh` applies the optimized zsh configuration; `shell` without a type and legacy options still use this flow. Fresh setups enable six OMZ plugins: `git sudo extract z history dirhistory`. The theme uses installed powerlevel10k or robbyrussell. Autosuggestions run asynchronously, syntax highlighting loads last, and fzf loads its existing completion and key-binding scripts directly. Node/Python use static PATH entries; version-manager integration loads when `nvm` / `pyenv` is first invoked. OMZ automatic update checks are disabled; use `./install.sh shell zsh --update` to update explicitly.

Powerlevel10k defaults to four Git status workers per terminal without dropping status details. Set `GITSTATUS_NUM_THREADS` before starting Zsh to override it (for example, `GITSTATUS_NUM_THREADS=8 zsh`). Pyenv initialization no longer rebuilds shims; run `pyenv rehash` if a newly installed Python command is missing.

Existing aliases, custom PATH entries, proxy settings, and plugin choices are preserved. Keep personal settings in the `.zshrc` user block or `~/.zshrc.local`. Settings appended after the generated configuration are also preserved. Use `--configure-only` to apply the configuration offline. The installer keeps the five most recent `.zshrc.bak.<timestamp>` backups and only replaces the file when its contents change.

```bash
./install.sh shell zsh                          # Original Zsh installation (shell still works)
./install.sh shell --dry-run                    # Preview operations
./install.sh shell --configure-only             # Update zsh config offline only
./install.sh shell --configure-only --dry-run   # Preview config migration
./install.sh shell --no-fonts                   # Skip fonts
```

For an existing Bash setup, choose **Shell configuration → 3) Bash Starship**. Starship provides the prompt. fzf uses fd to pick files (`Ctrl+T`) and directories (`Alt+C`), and `Ctrl+R` searches history. Run `frg pattern [directory]` to search file contents with ripgrep and filter the matching lines with fzf. Use `z keyword` to jump to a frequent directory or `zi` to pick one with fzf.

Option 2, the [Omarchy-style Bash preset](configs/omarchy/bash/README.en.md), includes the same five tools plus a theme, history settings, Readline bindings and bash-completion. Both profiles use `${XDG_CONFIG_HOME:-$HOME/.config}/joe/bash` and a single managed block in `.bashrc`. Switching profiles preserves personal content and backs up changed files. The login shell stays unchanged by default.

```bash
./install.sh shell bash --starship              # Starship + fzf + fd + rg + zoxide
./install.sh shell bash                         # Install the full Omarchy-style Bash preset
./install.sh shell bash --dry-run               # Preview operations
./install.sh shell bash --configure-only        # Deploy config offline with dependencies preinstalled
./install.sh shell bash --set-default           # Install and set Bash as the login shell
```

### Font Installation (Fonts)

Main menu item 7 (fonts), or `./install.sh fonts`, opens a numbered submenu with Fixedsys Excelsior (FSEX302) and JetBrains Mono, installed status, individual or all-font installation, and `b` to return to the main menu. After installation, the current submenu stays open.

Fonts are installed from the repository into `~/.local/share/fonts`, work offline, and require no sudo. JetBrains Mono 2.304 includes regular, bold, italic, and bold italic styles with its [SIL OFL license](fonts/jetbrains-mono/OFL.txt). `shell zsh` installs Fixedsys Excelsior by default; JetBrains Mono is available separately from the fonts menu. The Bash preset does not install fonts; a Nerd Font is recommended for Starship icons.

```bash
./install.sh fonts list                           # List fonts and installed status
./install.sh fonts install fsex302                # Install Fixedsys Excelsior
./install.sh fonts install jetbrains-mono         # Install JetBrains Mono
./install.sh fonts install --all                  # Install all fonts
./install.sh fonts install --dry-run --all        # Preview installation
```

### 2. Development Tools (Devtools)
Cross-distro development tools installation (supports apt/pacman/dnf/zypper):

Main menu item 3 (development tools) uses the same numbered list as item 2 (daily apps): installed status, individual or all-component installation, and `b` to return to the main menu. After installation, the current submenu stays open.

- **Node.js**: nvm + LTS version
- **Python**: pyenv (doesn't pre-install Python, you choose the version)
- **AI CLI**: Claude Code, Codex (`--ai` installs only these two), Gemini CLI, OpenCode, GitHub Copilot CLI, Grok Build
- **Editors**: Zed, VS Code
- **Terminal**: Ghostty
- **Game Engine**: Latest official stable Godot release (x86_64 / ARM64), verified with SHA-512; latest official stable Blender release (x86_64 / ARM64), verified with SHA-256 and registered in the desktop menu. Run `./install.sh tools install godot` or `blender` to install or upgrade; skips the download when already current
- **Others**: MiMo Code, CC Switch
- **Daily apps**: Brave Browser, ChatGPT Desktop, official Linux WeChat and QQ, Rime input method (rime-ice), Obsidian notes. Main menu item 2, or `./install.sh tools install brave` / `chatgpt` / `wechat` / `qq` / `rime` / `obsidian`. Not included in `devtools --all`, `tools install --all`, or `quick-start --yes`

Linux QQ reads the package URL from the official configuration and requests a temporary signed download link from the official API before downloading, avoiding HTTP 403 on unsigned links. Installation stops if signing or validation fails.

WeChat and QQ packages support resumable downloads: connection failures are retried automatically, and unfinished downloads are kept for the next run of the same install command (QQ obtains a fresh signature). The cache is stored in `${XDG_CACHE_HOME:-~/.cache}/joe/downloads` and removed after successful installation. Changed files or servers without resume support trigger a fresh download; failed integrity checks prevent installation. Requires `flock` (util-linux).

```bash
# ===== New syntax (recommended) =====
./install.sh tools                     # TUI interactive selection
./install.sh tools list                # List all components and status
./install.sh tools install node        # Install Node.js
./install.sh tools install claude      # Install Claude Code (prompts for deps)
./install.sh tools install --ai        # Install the AI group (Claude + Codex)
./install.sh tools install claude codex gemini  # Several at once
./install.sh tools update              # Update everything (official self-updaters)
./install.sh tools update claude node  # Update only the given components
./install.sh tools update --dry-run    # Preview what would run

# ===== Legacy syntax (still works) =====
./install.sh devtools              # TUI interactive selection
./install.sh devtools --list       # List all components
./install.sh devtools --node       # Install Node.js only
./install.sh devtools --python     # Install pyenv only
./install.sh devtools --claude     # Install Claude Code only
./install.sh devtools --codex      # Install Codex CLI only
./install.sh devtools --ai         # Install Claude Code and Codex
./install.sh devtools --gemini     # Install Gemini CLI only
./install.sh devtools --opencode   # Install OpenCode only
./install.sh devtools --copilot    # Install GitHub Copilot CLI only
./install.sh devtools --grok       # Install Grok Build only
```

`tools update <id...>` forwards `--only` to `update-all.sh`. Components without
a self-update path (Zed, VS Code, Ghostty, Brave) are rejected with the matching
`tools install <id>` command instead of being silently skipped.

Each `./install.sh update` run appends a per-item result (updated / skipped /
timeout / failed) to `${XDG_STATE_HOME:-~/.local/state}/joe/update.log` as
`time | status | item`. Set `JOE_UPDATE_LOG` to override the path; `--dry-run`
writes nothing.

### 3. MCP Servers
Install Model Context Protocol servers for AI coding assistants:

Main menu item 5 (MCP servers) also uses a numbered list with configured status, individual or all-server installation, and `b` to return. Code intelligence services are marked as alternatives (choose one), and Node/npx is checked before installation.

Main menu item 4 "休闲娱乐" (Entertainment) holds games / mod tools (currently Steam) with the same numbered list and `b` to return. These entries are not included in `devtools --all`; install one directly with `./install.sh tools install steam`.

- **filesystem** / **git**: File and code management
- **memory**: Conversation memory
- **context7**: Real-time documentation lookup
- **Code Intelligence**: codebase-memory-mcp, codegraph, serena (choose one)

Installed Gemini CLI, OpenCode, Grok Build, Zed, and VS Code receive the same MCP entries. Copilot CLI uses `copilot mcp add`. `filesystem` requires `FILESYSTEM_DIRS`. Running `./install.sh mcp <id>` again updates an entry when its command changes.

```bash
# ===== New syntax (recommended) =====
./install.sh mcp                   # TUI interactive selection
./install.sh mcp list              # List all MCPs and their status
./install.sh mcp install memory git  # Install specified servers
./install.sh mcp update filesystem # Re-run the installer to refresh one entry

# ===== Legacy syntax (still works) =====
./install.sh mcp --list            # = mcp list
./install.sh mcp memory git        # still supported
```

The `./install.sh mcp` TUI groups servers into files/repos, memory/docs and code
intelligence (pick one). If npx is missing, run `./install.sh tools install node` first.

`mcp list` and the menu read client settings in a single batch each time they open. A service counts as configured when joe detects at least one supported client and finds the service in every detected client. To test actual Claude Code connections, run `./install.sh doctor --mcp`.

**Tip**: When first using code intelligence MCPs, tell the AI to "index this project".

### 4. Agent Skills
Add professional skill templates for AI assistants:

- **Code Exploration**: Cross-project code navigation
- **Code Quality**: Code review standards
- **Repository Exploration**: Quickly understand new projects
- **Testing**: Testing strategies and implementation
- **Embedded**: Boot optimization and specialized skills
- **low-level-dev-skills**: 142 low-level development skills across 25 categories

```bash
./install.sh skills                                       # Enter a project path or press Enter to cancel
./install.sh skills --project . install gdb                # Use the current directory as the project
./install.sh skills --project "/path/my project"           # Skill group → category → checklist
./install.sh skills --project /path/to/proj list           # List skills and installation status for that project
./install.sh skills categories                             # List categories and skill counts (no project needed)
./install.sh skills --project /path/to/proj install gdb    # Install GDB skill into that project
./install.sh skills --project /path/to/proj gdb            # Legacy syntax, same result
./install.sh skills --project /path/to/proj --category kernel-dev --tui  # Open the kernel driver category directly
```

The skills menu separates existing/local skills (8) from low-level-dev-skills (142 skills in 25 categories). Choose a category, then select individual skills; nothing is preselected. Enter a number to open a submenu; `b`/`q` goes back one level. Installing or leaving a checklist returns to the current menu so you can choose another category. With `--category`, the installer opens a filtered checklist directly and exits afterward. Non-interactive installation requires skill names or an explicit `--all`.

Skills are installed **per project**. The main menu and `./install.sh skills` prompt for the project directory. Enter `.` for the current directory. Pass `--project <dir>` to list, install or update skills on the command line. `categories` and `--help` work without a project.

Gemini, OpenCode and MiMo discover the copy in `<project>/.agents/skills/` automatically. Claude Code, Codex, Grok Build and Copilot use relative symlinks to the same copy. The links keep working when you move the whole project. Reinstalling converts old absolute links. If a file or directory already occupies a link location, the installer keeps it and reports the conflict.

`status` and `doctor` default to the current directory and accept `--project <dir>`. `status` counts skills whose contents match the repository and whose links are intact. `doctor` checks copies and links for the project's selected skills, so unused skills do not count as missing. It also validates the repository's skill definitions separately.

## Common Commands

```bash
./install.sh                   # Main menu
./install.sh fonts list        # List fonts and status
./install.sh tools list        # List tools and status
./install.sh mcp list          # List MCP servers
./install.sh status            # One-screen summary of tools / MCP / skills
./install.sh status --short    # Single line, for scripts
./install.sh doctor            # Environment check
./install.sh --help            # Help
```

## Troubleshooting

- [Troubleshooting guide](docs/TROUBLESHOOTING.md) - common problems and fixes
- [Ghostty terminal fix](docs/GHOSTTY_FIX.md) - terminfo, desktop integration, and Fixedsys font priority
- [Migration guide](docs/MIGRATION.md) - 1.x to 2.0

Quick Ghostty fix:
```bash
./install.sh repair-ghostty              # Repair terminfo, desktop integration, and Fixedsys font priority
./install.sh repair-ghostty --user-only  # Current user only; do not write system terminfo
```

The repair command and `./install.sh tools install ghostty` deploy a user font rule at `${XDG_CONFIG_HOME:-$HOME/.config}/fontconfig/conf.d/99-fixedsys-explicit.conf`. The `shell` configuration step also merges this rule while preserving other user font rules; `--no-config` skips it. Only when an application explicitly requests `Fixedsys Excelsior`, the rule sets the family order to Fixedsys → Noto Sans Mono CJK SC → Noto Color Emoji and removes the generic `monospace` entry from that request. This prevents Chinese language rules from taking priority over Fixedsys; other families and ordinary `monospace` requests are unaffected.

Changed rules are backed up, keeping the latest five backups, and the font cache is refreshed when `fc-cache` is available. Missing fallback fonts are not installed. Restart Ghostty afterward and verify Latin text, Chinese, and emoji under the same `zh_CN.UTF-8` locale as the desktop; see the [font repair guide](docs/GHOSTTY_FIX.md#fixedsys-字体优先级修复).

The repair also updates `~/.local/bin/joe-ghostty`: each window starts a separate process so it loads the currently installed input-method module; on X11 with `wmctrl`, it activates only newly created Ghostty windows, using `xprop` to confirm focus and briefly retry rejected requests; Wayland keeps native focus behavior. Existing Cinnamon custom shortcuts that directly execute `ghostty` are backed up and migrated to this launcher, and Cinnamon's cached shortcut commands are refreshed immediately. Other custom commands and global focus settings are preserved.

## Maintenance Commands

`quick-start` and `install-all` use the directory where you run the command for skill installation and health checks. Starting in your home directory or `/` skips skill installation. To deploy only development tools, run `./install.sh quick-start --only devtools`.

```bash
# Install everything (recommended for new machines, asks for confirmation)
./install.sh install-all
./install.sh quick-start            # Guided deploy: shell/tools/MCP/skills/doctor
./install.sh quick-start --yes      # Non-interactive, install everything
./install.sh quick-start --skip shell   # Drop one stage

# Environment check
./install.sh doctor                  # Check installation status
./install.sh doctor --quiet          # Show problems only

# Update
./install.sh update                  # Update installed components

# Config sync
./install.sh config list             # Show the config mapping
./install.sh config export           # Export this machine's config
```

### Omarchy Desktop Configuration

The [Omarchy configuration archive and manual restore guide](configs/omarchy/README.en.md) includes floating-workspace maximize and input-candidate fixes, a native Wayland launcher for ChatGPT Desktop, and an optional monitor scaling example. Validated on Omarchy 4.5.0 / Hyprland 0.56.2 with Lua configuration; apply selectively by hand. General configuration import/export and Shell configuration copying do not install these files.

The same directory also holds a [Bash preset](configs/omarchy/bash/README.en.md), installed separately with `shell bash` without applying desktop configuration.

## Options

### Zsh Options (`shell` / `shell zsh`)
```bash
--dry-run              # Preview without writing configuration, backups, or logs
--configure-only       # Update zsh config offline only; no packages, downloads, default-shell changes, or fonts/.config copies
--no-fonts             # Skip font installation
--no-config            # Skip .config copy
--no-p10k              # Skip powerlevel10k
--no-fastfetch         # Skip fastfetch
--no-default-plugins   # Fresh config enables only git; preserve existing plugin choices
--clean-backups        # Clean old backups (keep last 5)
-u, --update           # Update installed components
```

### Bash Options (`shell bash`)

| Option | Purpose |
|---|---|
| `--starship` | Enable Starship, fzf, fd, rg and zoxide with your existing Starship theme, history and completion settings |
| `--dry-run` | Preview dependencies and configuration without changing files |
| `--configure-only` | Deploy configuration offline without installing dependencies or changing the login shell; supports `--dry-run` |
| `--set-default` | Set Bash as the login shell after installation; cannot be combined with `--configure-only` |
| `--help` | Show Bash installer help |

### Fonts Options

| Option | Purpose |
|---|---|
| `list` / `status` | List fonts and installed status without making changes |
| `install fsex302` | Install Fixedsys Excelsior (FSEX302) |
| `install jetbrains-mono` | Install JetBrains Mono; multiple font ids can be supplied together |
| `install --all` | Explicitly install all fonts |
| `install --dry-run <id...>` / `install --dry-run --all` | Preview installation without changing files or the font cache |
| `--help` | Show font command help |

### Devtools Options
```bash
--tui                  # Force TUI selection interface
--list                 # List all components and status
--node                 # Install Node.js toolchain only
--python               # Install Python toolchain only
--claude               # Install Claude Code only
--codex                # Install Codex CLI only
--ai                   # Install Claude Code and Codex
--gemini               # Install Gemini CLI only
--opencode             # Install OpenCode only
--copilot              # Install GitHub Copilot CLI only
--grok                 # Install Grok Build only
--zed                  # Install Zed editor only
--vscode               # Install VS Code only
--ghostty              # Install Ghostty terminal only
--brave                # Install Brave browser only
--mimo                 # Install MiMo Code only
--chatgpt              # Install ChatGPT Desktop only
--ccswitch             # Install CC Switch only
--godot                # Install/update the latest official stable Godot release
--blender              # Install/update the latest official stable Blender release
--wechat               # Install official Linux WeChat only
--qq                   # Install official Linux QQ only
--rime                 # Install/repair Rime (rime-ice), preserving personal dictionaries
--obsidian             # Install Obsidian notes only (official .deb / AppImage; re-run to upgrade)
--steam                # Install Steam only (entertainment; excluded from --all)
```

Run `./install.sh tools install rime` again (or select Rime in main menu item 2) to repair an existing installation. It installs the Fcitx 5 GTK/Qt frontends and Rime Lua plugin, recompiles rime-ice, merges the input-method list and left Alt+Shift shortcuts, and selects Fcitx 5 through `im-config` when available. Personal dictionaries, other input methods, and unrelated environment variables are preserved. Changed configuration is backed up, keeping the latest five copies.

Deployment failures are reported; incomplete existing dictionary directories are preserved for recovery. In a desktop session, the old Fcitx 4 daemon exits gracefully and Fcitx 5 restarts; old packages are not automatically removed. Close and reopen existing applications such as Ghostty so they can load the newly installed input-method module. `doctor` checks the compiled rime-ice files and input-method list, and warns about login configuration that still selects Fcitx 4 or a remaining old daemon.

### MCP Options
```bash
--tui                  # Force TUI selection interface
--list                 # List all MCP servers
filesystem git         # Install specified MCPs (supports multiple)
list / install / update  # New action syntax, equivalent to the options above
```

### Skills Options

| Option | Purpose |
|---|---|
| `--project <dir>` | Choose the target project using `.`, a relative path or a quoted path with spaces |
| `--tui` | Open group/category submenus; with `--category`, open a filtered checklist directly |
| `--list` | List skills and installation status |
| `--categories` | List categories and skill counts |
| `--category <name>` | Filter by category; repeat to combine categories; supports `--list`, `--tui`, `--all` and skill names |
| `--all` | Explicitly install all skills, limited to selected categories when filters are supplied |
| `list` / `categories` / `install <skill>` | New action syntax, equivalent to `--list` / `--categories` / positional skill names |

Categories and counts come from `skills/categories.tsv` and the skill directories. Existing and custom skills belong to `local`. See the [low-level-dev-skills catalog](skills/low-level-dev-skills.md).

## System Support

Requires bash >= 4.4 (empty-array expansion under `set -u`) plus GNU coreutils/findutils.

Verified distributions:

| Distribution | Package Manager | Status |
|--------------|----------------|--------|
| Ubuntu 24.04 / 22.04 | apt | ✅ |
| Linux Mint 22.3 | apt | ✅ |
| Arch Linux / CachyOS | pacman | ✅ |
| Fedora | dnf | ✅ |
| openSUSE | zypper | ✅ |

## FAQ

### No Python after pyenv installation?
This is normal, you need to manually select a version:
```bash
pyenv install --list      # View available versions
pyenv install 3.12.0      # Install specific version
pyenv global 3.12.0       # Set as global version
```

### MCP servers not working?
1. Check connection status: `claude mcp list` (or `codex mcp list`)
2. Code intelligence MCPs need indexing first: tell the AI "index this project"
3. View detailed logs: `~/.claude/mcp.log`

### How to make AI assistants use MCPs?
The most effective way is to put rule files in the project root:
```bash
cp ~/.joe/templates/AGENTS.md /your/project/
cp ~/.joe/templates/CLAUDE.md /your/project/
```

### Which code intelligence MCP to choose?
- **Large repos (>5000 files)**: `codebase-memory-mcp` (constant query latency)
- **Need semantic search**: `codegraph`
- **Need precise refactoring**: `serena` (depends on LSP)

See [`skills/code-exploration/SKILL.md`](skills/code-exploration/SKILL.md) for details.

## Project Structure

```
joe/
├── install.sh              # Main entry, command router and menu
├── scripts/
│   ├── commands/           # tools/mcp/skills/fonts action adapters
│   ├── lib/                # Distro / Node / zsh migration / dependencies and font catalog
│   ├── ui/                 # TUI components
│   ├── install_shell.sh    # Original Zsh environment installation
│   ├── install_bash.sh     # Omarchy-style Bash installation
│   ├── install_fonts.sh    # User font installation
│   ├── install_devtools.sh # Development tools installation
│   ├── install_mcp_servers.sh  # MCP installation
│   ├── install_skills.sh   # Skills installation
│   ├── doctor.sh           # Environment check
│   ├── update-all.sh       # Update tools
│   └── sync-configs.sh     # Config sync
├── skills/                 # Agent skill templates
├── templates/              # Project rules and zsh configuration templates
├── .config/                # Config files (Ghostty, etc.)
└── fonts/                  # FSEX302 and JetBrains Mono fonts and license
```

## Advanced Usage

### Environment Variables
```bash
JOE_INSTALL_DIR=~/my-joe    # Custom install directory (default ~/.joe)
PROXY_URL=http://proxy:7890 # Use proxy
```

### Offline Installation
```bash
# On a machine with internet
git clone --depth 1 https://github.com/IotaHydrae/joe.git
cd joe
./install.sh devtools --list  # Confirm needed components

# Package
tar czf joe.tar.gz joe/

# On offline machine
tar xzf joe.tar.gz
cd joe
./install.sh shell zsh --configure-only  # Update Zsh configuration offline
./install.sh shell bash --configure-only # Deploy Bash config offline (dependencies preinstalled)
```

### Contributing
Issues and Pull Requests are welcome!

### License
MIT License

---

**Tip**: Use `--dry-run` to preview before first run.
