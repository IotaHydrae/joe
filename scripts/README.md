# scripts — 安装器与维护脚本

从仓库根目录运行 `./install.sh` 打开统一菜单，也可用子命令按需执行：

| 子命令 | 实现文件 |
|---|---|
| `shell` / `shell zsh` | `install_shell.sh`（原有 Zsh 流程） |
| `shell bash` | `install_bash.sh`（Omarchy 风格 Bash 或 `--starship`） |
| `fonts` | `commands/fonts.sh` → `install_fonts.sh`；清单位于 `lib/fonts.sh` |
| `devtools` | `install_devtools.sh` |
| `mcp` | `install_mcp_servers.sh` |
| `skills` | `install_skills.sh` |
| `doctor` | `doctor.sh` |
| `update` | `update-all.sh` |
| `repair-ghostty` | `repair_ghostty.sh` |
| `configs` | `sync-configs.sh` |
| `quick-start` | `commands/quickstart.sh` (旧名 `bootstrap`) |

`tui_module.sh` 与 `lib_*.sh` 是同目录的共享库；`.config/`、`fonts/`、`.p10k.zsh`、`skills/`、`configs/` 等资产留在仓库根目录。脚本应分别解析脚本目录和仓库根目录，不能依赖调用者的当前工作目录。

```bash
./install.sh devtools --list
./install.sh skills --project . --category kernel-dev --tui
./install.sh shell --dry-run
./install.sh shell --configure-only --dry-run
./install.sh shell bash --configure-only --dry-run
./install.sh fonts install --dry-run --all
```

主菜单第 1 项先选择 Zsh 或 Bash，空输入不安装，`b` / `q` 返回主菜单。Zsh 与 `shell` / `shell zsh` 共用原来的 `templates/zshrc.zsh` 和 `lib/zsh.sh`，`configs/zshrc` 同步保存可移植模板。新配置使用六个 OMZ 插件、单一主题、异步自动建议和最后加载的语法高亮；fzf 直接加载已有脚本，Node/Python 使用固定 PATH，`nvm` / `pyenv` 首次调用时再初始化。OMZ 不自动检查更新，使用 `shell zsh --update` 显式更新。

`shell --configure-only` 仅离线迁移 zsh 配置，可叠加 `--dry-run`；不会安装软件、下载、切换默认 shell 或复制字体/.config。迁移保留已有插件选择以及用户区块中的别名、自定义 PATH 和代理设置，也支持 `~/.zshrc.local`。改写前生成 `.zshrc.bak.<timestamp>` 备份并保留最近 5 份，内容相同时不重复写入。新配置默认插件为 `git sudo extract z history dirhistory`；`--no-default-plugins` 时仅启用 `git`。

`shell bash --starship` 在现有 Bash 中接入 Starship、fzf、fd、rg 和 zoxide。`shell bash` 还会启用 Omarchy 主题、历史设置、Readline 快捷键和 bash-completion。两种模式共用 `${XDG_CONFIG_HOME:-$HOME/.config}/joe/bash` 和 `.bashrc` 中的一个加载区块，保留个人内容并备份改动。支持 `--dry-run`、离线 `--configure-only` 和显式切换登录 Shell 的 `--set-default`，后两项不能同用。默认不切换登录 Shell，不复制桌面配置或字体。详见 [Bash 预设说明](../configs/omarchy/bash/README.md)。

开发工具、MCP 和 skills 默认不勾选任何项；非交互安装须明确安装项或 `--all`。日常软件（Brave 浏览器、ChatGPT Desktop、微信、QQ、Rime 输入法）不包含在 `--all` 或 `quick-start --yes` 中，可在主菜单第 2 项「日常软件」选择安装，或通过 `./install.sh tools install <id>` / `./install.sh devtools --<id>` 单独安装。

主菜单第 7 项「字体安装」或 `./install.sh fonts` 打开编号子菜单，包含 Fixedsys Excelsior（`fsex302`）和 JetBrains Mono（`jetbrains-mono`），支持查看状态、单项或全部安装、`b` 返回。`fonts list` / `fonts status` 只读；`fonts install <id...>`、`fonts install --all` 安装指定字体，带 `--dry-run` 可预览。字体和许可证随仓库提供；字体安装到 `~/.local/share/fonts`，无需网络或 sudo。JetBrains Mono 2.304 的四种基本字形位于 `fonts/jetbrains-mono/`；`shell` 默认安装 FSEX302。

`skills` 和 `skills --tui` 会先询问项目目录，输入 `.` 选择当前目录，直接回车取消。指定 `--project <目录>` 可跳过询问。菜单分为「原有/本地技能」和「low-level-dev-skills」，后者按 25 个分类展示勾选列表。编号进入，`b`/`q` 返回上一级，安装后可继续选其他分类。`skills --project . --category <name> --tui` 直接打开指定分类的勾选列表。
