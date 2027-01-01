# Bash 的 Starship 联动与 Omarchy 预设

打开 Joe 主菜单第 1 项「Shell 配置」。已有 Bash 配置时选 **3) Bash Starship**，需要完整 Omarchy 风格时选 **2) Bash Omarchy**。也可以从仓库根目录运行以下命令。

```bash
./install.sh shell bash --starship                 # 沿用个人设置
./install.sh shell bash --starship --dry-run       # 预览
./install.sh shell bash --starship --configure-only # 已安装工具时离线配置
./install.sh shell bash
./install.sh shell bash --dry-run
./install.sh shell bash --configure-only
# 如需替换当前登录 Shell，显式选择；重新登录生效：
./install.sh shell bash --set-default
```

两种模式都接入 Starship、fzf、fd、rg 和 zoxide。`--starship` 仅部署 `init.bash`，沿用个人 `STARSHIP_CONFIG` 或 Starship 默认配置，保留历史设置和 Readline 配置。省略该选项时还会加载 Omarchy 主题、历史设置、`inputrc` 和 bash-completion。切换模式时更新同一段 `.bashrc` 入口，旧模式的主题和 `inputrc` 文件可以保留在磁盘上。

默认保留当前登录 Shell，可直接运行 `bash` 体验。`--configure-only` 不安装软件、不联网、不切换默认 Shell，不能与 `--set-default` 同用。

安装器支持 apt（Mint/Ubuntu/Debian）、pacman、dnf、zypper，优先使用已安装的工具和系统软件包。系统源没有 Starship 时，下载官方最新稳定版 Linux x86_64/aarch64 musl 二进制，并用同一 Release 的 SHA-256 校验文件验证；校验失败时停止，不修改 Bash 配置。配置写入使用 Python 3。

配置复制到 `${XDG_CONFIG_HOME:-~/.config}/joe/bash/`，在 `~/.bashrc` 中添加一个带 `joe Bash preset` 标记的加载入口，保留个人配置与符号链接。更改前生成 `.bak.<时间戳>` 备份，各文件保留最近 5 份；重复执行且内容未变化时不新增备份。请用新开的 Bash 会话加载，安装器不会重载当前会话。

- `Ctrl+R` 搜索历史命令。`Ctrl+T` 用 fd 和 fzf 选文件并插入路径，`Alt+C` 选目录并进入。直接运行 `fzf` 也会用 fd 列出文件。
- `frg 'TODO|FIXME' scripts` 用 rg 搜索 `scripts` 里的正文，再用 fzf 筛选。回车输出选中行的路径、行号和内容。省略目录时搜索当前目录，直接运行 `frg` 可输入搜索词。
- `z 关键字` 用 zoxide 跳转常用目录，`zi` 通过 fzf 选择。普通 `cd` 保持不变。
- Omarchy 模式用上下键按当前输入搜索历史，Tab/Shift+Tab 循环补全。该模式将 `STARSHIP_CONFIG` 指向预设的 `starship.toml`，显示 Git 分支和状态。建议使用 Nerd Font 显示图标。两种模式都不会改写 `~/.config/starship.toml`。

文件和正文搜索只在使用时运行，包含隐藏文件，排除 `.git` 并遵循工具的忽略规则。Debian、Ubuntu、Mint 的 `fd-find` 提供 `fdfind`，预设会直接调用它。如果还没有 `fd` 命令或别名，预设会设置 `alias fd=fdfind`。两者都缺失时用 `rg --files` 列文件。已有的 `FZF_DEFAULT_COMMAND`、`FZF_CTRL_T_COMMAND`、`FZF_ALT_C_COMMAND` 和 `frg` 优先。

`init.bash` 仅在交互式 Bash 加载，不开启严格模式，重复 source 也只初始化一次。兼容 Arch 和 Mint 的 fzf 脚本位置，旧版 fzf 没有 `--bash` 时仍能正常启动。已有 Omarchy 配置加载了相应函数时，跳过 Starship/fzf/zoxide 的重复初始化；工具缺失时跳过该工具。

预设来自本机 **Omarchy 4.5.0-3（2026-11-12）**。`inputrc` 与 `starship.toml` 原样保存自 `/usr/share/omarchy/default/bash/inputrc` 和 `/usr/share/omarchy/config/starship.toml`。`init.bash` 根据其 `shell`/`init` 改写，增加 fd 和 rg 搜索、跨发行版路径与重复加载检查。不依赖 `/usr/share/omarchy`，不包含 mise、Omarchy 专属命令或个人 SSH 函数。

恢复时删除 `~/.bashrc` 中 `# >>> joe Bash preset >>>` 至 `# <<< joe Bash preset <<<` 的区域，或在确认没有新增个人修改后还原对应备份；随后可删除 `~/.config/joe/bash/`。若使用过 `--set-default`，再用 `chsh -s "$(command -v zsh)"` 等命令选回原登录 Shell。
