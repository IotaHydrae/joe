#!/usr/bin/env bash
# Migrate zsh configuration without sourcing the old file or running installers.

configure_zshrc() {
    if ! command -v python3 >/dev/null 2>&1; then
        printf '[ERROR] python3 is required to configure zsh safely.\n' >&2
        return 1
    fi
    python3 - "$1" "$HOME/.zshrc" "${DRY_RUN:-false}" \
        "${NO_P10K:-false}" "${NO_DEFAULT_PLUGINS:-false}" "$2" <<'PY'
import datetime
import os
from pathlib import Path
import re
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
from typing import List, Optional, Tuple

USER_START = '# >>> joe user configuration >>>'
USER_END = '# <<< joe user configuration <<<'
GENERATED_END = '\n# <<< joe generated configuration <<<\n'
LEGACY_GENERATED_END = '\nunset _joe_source\n'
LEGACY_PYENV_BLOCK = (
    '\nexport PYENV_ROOT="$HOME/.pyenv"\n'
    '[[ -d $PYENV_ROOT/bin ]] && export PATH="$PYENV_ROOT/bin:$PATH"\n'
    'eval "$(pyenv init - zsh)"\n'
    'eval "$(pyenv virtualenv-init -)"\n'
)
OLD_DEFAULTS = [
    'git', 'sudo', 'extract', 'colored-man-pages', 'colorize', 'z', 'history',
    'aliases', 'dirhistory', 'web-search', 'command-not-found', 'you-should-use',
]
MANUAL_PLUGINS = {'zsh-autosuggestions', 'zsh-syntax-highlighting', 'nvm', 'pyenv'}


def extract_plugin_list(text: str) -> Tuple[Optional[List[str]], List[Tuple[int, int]]]:
    """Read static assignments only; no old shell code is ever evaluated."""
    plugins = None
    spans = []
    pattern = re.compile(r'(?m)^[ \t]*plugins\s*(\+?=)\s*')
    for match in pattern.finditer(text):
        position = match.end()
        if match.group(1) != '=' or position >= len(text) or text[position] != '(':
            raise ValueError('Dynamic plugins configuration is unsupported.')
        quote = None
        escaped = False
        comment = False
        end = None
        for cursor in range(position + 1, len(text)):
            char = text[cursor]
            if comment:
                if char == '\n':
                    comment = False
                continue
            if escaped:
                escaped = False
                continue
            if char == '\\' and quote != "'":
                escaped = True
                continue
            if quote:
                if char == quote:
                    quote = None
                continue
            if char in "'\"":
                quote = char
            elif char == '#':
                comment = True
            elif char == '(':
                raise ValueError('Nested plugins expressions are unsupported.')
            elif char == ')':
                end = cursor
                break
        if end is None:
            raise ValueError('Unclosed plugins list.')
        newline = text.find('\n', end)
        line_end = len(text) if newline == -1 else newline
        if not re.fullmatch(r'[ \t]*(?:#[^\n]*)?', text[end + 1:line_end]):
            raise ValueError('Commands after a plugins assignment are unsupported.')
        try:
            plugins = shlex.split(text[position + 1:end], comments=True)
        except ValueError as error:
            raise ValueError('Invalid plugins list.') from error
        if any(not re.fullmatch(r'[A-Za-z0-9_.+-]+', plugin) for plugin in plugins):
            raise ValueError('Dynamic plugins configuration is unsupported.')
        spans.append((match.start(), line_end + (newline != -1)))
    return plugins, spans


def normalized_path(value: str, home: str) -> str:
    for variable, replacement in (('${HOME}', home), ('$HOME', home),
                                   ('${NVM_DIR}', home + '/.nvm'), ('$NVM_DIR', home + '/.nvm'),
                                   ('${PYENV_ROOT}', home + '/.pyenv'), ('$PYENV_ROOT', home + '/.pyenv')):
        value = value.replace(variable, replacement)
    if value.startswith('~/'):
        value = home + value[1:]
    return value


def sole_managed_path(line: str, home: str) -> bool:
    match = re.match(r'^(?:(?:\[\[?.*?\]\]?)[ \t]*(?:&&|\|\|)[ \t]*)?(?:export\s+)?PATH\s*=\s*(.+)$', line)
    if not match:
        return False
    try:
        values = shlex.split(match.group(1), comments=True)
    except ValueError:
        return False
    if len(values) != 1:
        return False
    managed = {home + suffix for suffix in ('/.local/bin', '/.nvm/current/bin',
                '/.pyenv/bin', '/.pyenv/shims', '/.mimocode/bin', '/.grok/bin',
                '/.cargo/bin', '/.fzf/bin')}
    parts = [normalized_path(part, home) for part in values[0].split(':')]
    return len(parts) > 1 and all(part in managed or part in ('$PATH', '${PATH}') for part in parts)


def managed_line(line: str, home: str) -> bool:
    value = line.strip()
    if not value:
        return False
    if value in ('# >>> joe Node runtime >>>', '# <<< joe Node runtime <<<'):
        return True
    if re.match(r'^(?:export\s+)?ZSH_THEME\s*=', value):
        return True
    match = re.match(r'^(?:export\s+)?(ZSH|NVM_DIR|PYENV_ROOT)\s*=\s*(.*)$', value)
    if match:
        try:
            tokens = shlex.split(match.group(2), comments=True)
        except ValueError:
            return False
        suffix = {'ZSH': '/.oh-my-zsh', 'NVM_DIR': '/.nvm', 'PYENV_ROOT': '/.pyenv'}[match.group(1)]
        return len(tokens) == 1 and normalized_path(tokens[0], home) == home + suffix
    if sole_managed_path(value, home):
        return True
    if re.match(r'^eval\s+[\'\"]?\$\((?:command\s+)?pyenv\s+(?:init|virtualenv-init)\b', value):
        return True
    # Match an optional file-test guard followed by one source statement.
    source = re.match(r'^(?:(?:\[\[?.*?\]\]?)[ \t]*(?:&&|\|\|)[ \t]*)?(?:source|\\?\.)\s+(.+)$', value)
    if source:
        try:
            tokens = shlex.split(source.group(1), comments=True)
        except ValueError:
            return False
        if not tokens:
            return False
        path = normalized_path(tokens[0], home)
        if len(tokens) != 1 and not (len(tokens) == 2 and tokens[1] == '--no-use' and path.endswith('/.nvm/nvm.sh')):
            return False
        return any(path.endswith(suffix) for suffix in (
            '/oh-my-zsh.sh', '/powerlevel10k.zsh-theme', '/.p10k.zsh', '/.fzf.zsh',
            '/zsh-autosuggestions.zsh', '/zsh-syntax-highlighting.zsh',
            '/.fzf/shell/completion.zsh', '/.fzf/shell/key-bindings.zsh',
            '/.nvm/nvm.sh', '/.nvm/bash_completion', '/.local/bin/env',
        )) or 'p10k-instant-prompt-' in path
    return False


def migrate_user_commands(text: str, spans: List[Tuple[int, int]], home: Path) -> str:
    for begin, end in reversed(spans):
        text = text[:begin] + text[end:]
    boilerplate = set()
    upstream = home / '.oh-my-zsh/templates/zshrc.zsh-template'
    if upstream.is_file():
        boilerplate = {line.strip() for line in upstream.read_text(encoding='utf-8').splitlines()
                       if line.lstrip().startswith('#')}
    kept = []
    stack = []
    for line in text.splitlines():
        stripped = line.strip()
        if stripped in boilerplate:
            continue
        if managed_line(line, str(home)):
            continue
        if re.match(r'^if\b', stripped) and re.search(r'\bthen\s*(?:#.*)?$', stripped):
            stack.append(len(kept))
            kept.append(line)
            continue
        if re.fullmatch(r'fi\s*(?:#.*)?', stripped) and stack:
            opening = stack.pop()
            content = kept[opening + 1:]
            if not any(item.strip() and not item.lstrip().startswith('#') and
                       item.strip() not in ('else', 'then') for item in content):
                del kept[opening:]
            else:
                kept.append(line)
            continue
        # Empty lines left after stripping known init snippets are collapsed below.
        kept.append(line)
    result = '\n'.join(kept).strip('\n')
    return re.sub(r'\n{3,}', '\n\n', result)


def split_managed_config(text: str) -> Tuple[str, str, str]:
    before, start, rest = text.partition(USER_START)
    user, end, after = rest.partition(USER_END)
    if not start or not end or text.count(USER_START) != 1 or text.count(USER_END) != 1:
        raise ValueError('Missing, misplaced, or repeated joe user markers.')
    return before, user.strip('\n'), after


def render_config(template: str, old: str, home: Path, p10k: bool, defaults: bool) -> str:
    before, _, after = split_managed_config(template)
    default_plugins, plugin_spans = extract_plugin_list(before)
    if len(plugin_spans) != 1 or default_plugins is None or not after.endswith(GENERATED_END):
        raise ValueError('The repository zsh template needs one plugin list and an end marker.')

    appended = ''
    if USER_START in old or USER_END in old:
        old_before, user, old_after = split_managed_config(old)
        _, end, appended = old_after.partition(GENERATED_END)
        if not end:
            # Older versions ended with the widget loop's cleanup line.
            _, end, appended = old_after.partition(LEGACY_GENERATED_END)
        if not end:
            raise ValueError('Cannot find the end of the generated zsh config. Check it before retrying.')
        # The old Python installer could append its eager init after the managed config.
        appended = appended.replace(LEGACY_PYENV_BLOCK, '', 1)
        old_before = old_before.replace('\nplugins=("${_joe_plugins[@]}")\n', '\n', 1)
        plugins, _ = extract_plugin_list(old_before)
    else:
        plugins, spans = extract_plugin_list(old)
        user = migrate_user_commands(old, spans, home)

    if re.search(r'(?m)^\s*plugins\s*\+?=', user):
        raise ValueError('Plugins assignments inside the user block are unsupported.')
    early_settings = (
        r'ZSH|NVM_DIR|PYENV_ROOT|ZSH_CUSTOM|ZSH_CACHE_DIR|CASE_SENSITIVE|'
        r'HYPHEN_INSENSITIVE|DISABLE_COMPFIX|ZSH_COMPDUMP'
    )
    if re.search(rf'(?m)^\s*(?:export\s+)?(?:{early_settings})\s*=', user):
        raise ValueError('Custom pre-Oh-My-Zsh settings need manual migration.')

    if plugins is None:
        plugins = default_plugins if defaults else ['git']
    elif plugins == OLD_DEFAULTS:
        plugins = default_plugins
    selected = ' '.join(dict.fromkeys(p for p in plugins if p not in MANUAL_PLUGINS))
    begin, end = plugin_spans[0]
    before = f'{before[:begin]}plugins=({selected})\n{before[end:]}'
    before = before.replace('JOE_ZSH_USE_P10K=1', f'JOE_ZSH_USE_P10K={int(p10k)}', 1)
    user_lines = user + '\n' if user else ''
    return f'{before}{USER_START}\n{user_lines}{USER_END}{after}{appended}'


def validate_config(config: str, dry_run: bool) -> None:
    zsh = shutil.which('zsh')
    if not zsh:
        if not dry_run:
            raise ValueError('zsh is required to validate configuration.')
        return
    try:
        result = subprocess.run([zsh, '-f', '-n'], input=config, text=True,
                                capture_output=True, timeout=10)
    except subprocess.TimeoutExpired as error:
        raise ValueError('Timed out validating the generated zsh configuration.') from error
    if result.returncode:
        raise ValueError('Generated zsh configuration failed syntax validation.')


def create_backup(requested: Path, target: Path) -> Path:
    stamp = datetime.datetime.now().strftime('%Y%m%d%H%M%S')
    index = 0
    while True:
        suffix = f'.{index}' if index else ''
        backup = requested.with_name(f'{requested.name}.bak.{stamp}{suffix}')
        try:
            fd = os.open(backup, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            index += 1
            continue
        try:
            with os.fdopen(fd, 'wb') as dest, target.open('rb') as source:
                shutil.copyfileobj(source, dest)
            shutil.copystat(target, backup)
        except OSError:
            backup.unlink()
            raise
        return backup


def prune_backups(requested: Path, retention: int) -> None:
    pattern = re.compile(re.escape(requested.name) + r'\.bak\.(\d{14})(?:\.(\d+))?')
    backups = []
    for path in requested.parent.iterdir():
        match = pattern.fullmatch(path.name)
        if match and not path.is_symlink() and path.is_file():
            backups.append((match[1], int(match[2] or 0), path))
    for _, _, path in sorted(backups, reverse=True)[retention:]:
        path.unlink()


def write_config(requested: Path, target: Path, config: str, exists: bool) -> None:
    mode = stat.S_IMODE(target.stat().st_mode) if exists else 0o644
    fd, filename = tempfile.mkstemp(prefix=f'.{target.name}.', dir=target.parent)
    staged = Path(filename)
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as output:
            output.write(config)
            output.flush()
            os.fsync(output.fileno())
        staged.chmod(mode)
        if exists:
            print(f'Backed up zsh configuration to {create_backup(requested, target)}')
        staged.replace(target)
    finally:
        if staged.exists():
            staged.unlink()


def main(
    template_path: Path, requested: Path, dry_run: bool, p10k: bool, defaults: bool,
    retention: int,
) -> None:
    target = requested.resolve()
    exists = target.exists()
    if exists and not target.is_file():
        raise ValueError('The zsh configuration target is not a regular file.')
    old = target.read_text(encoding='utf-8') if exists else ''
    template = template_path.read_text(encoding='utf-8')
    config = render_config(template, old, requested.parent, p10k, defaults)
    validate_config(config, dry_run)
    if config == old:
        print('Zsh configuration is already up to date.')
        return
    if dry_run:
        print('Dry run: would update ~/.zshrc and preserve personal commands with a timestamped backup.')
        return

    write_config(requested, target, config, exists)
    try:
        prune_backups(requested, retention)
    except OSError as error:
        print(f'[WARNING] Could not clean up old zsh backups: {error}', file=sys.stderr)
    print('Updated zsh configuration; personal commands were preserved.')


if __name__ == '__main__':
    template_path, requested_path, dry_run, no_p10k, no_defaults, retention = sys.argv[1:]
    try:
        main(Path(template_path), Path(requested_path), dry_run == 'true',
             no_p10k != 'true', no_defaults != 'true', int(retention))
    except (OSError, RuntimeError, ValueError) as error:
        print(f'[ERROR] {error} No changes were made to .zshrc.', file=sys.stderr)
        sys.exit(1)
PY
}
