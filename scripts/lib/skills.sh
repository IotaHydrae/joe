#!/usr/bin/env bash
# 项目级技能的实体目录、代理链接目录和 SKILL.md 头部读取。
# 调用方先加载 lib/agents.sh。目录只需按当前环境探测一次。

set_skill_dirs() {
    local project="${1:?缺少项目目录}" agent
    SKILL_ROOT="$project/.agents/skills"
    SKILL_LINK_DIRS=()
    for agent in claude codex grok; do
        if _has_bin "$agent"; then
            SKILL_LINK_DIRS+=("$project/.$agent/skills")
        fi
    done
    if _has_bin copilot || [ -d "$HOME/.copilot" ]; then
        SKILL_LINK_DIRS+=("$project/.copilot/skills")
    fi
}

# 仅提取首个 frontmatter 中的两个单行字段，正文可能很长。
read_skill_header() {
    local line value
    SKILL_NAME=''
    SKILL_DESCRIPTION=''
    SKILL_ERROR='缺少 YAML frontmatter'
    {
        IFS= read -r line || return 1
        [[ $line =~ ^---[[:space:]]*$ ]] || return 1
        while IFS= read -r line || [[ -n $line ]]; do
            [[ $line =~ ^---[[:space:]]*$ ]] && break
            [[ -n $SKILL_NAME && -n $SKILL_DESCRIPTION ]] && continue
            [[ $line =~ ^[[:space:]]*(name|description):[[:space:]]*(.*)$ ]] || continue
            value=${BASH_REMATCH[2]%$'\r'}
            value=${value#[\"\']}
            value=${value%[\"\']}
            case "${BASH_REMATCH[1]}" in
                name) SKILL_NAME="$value" ;;
                description) SKILL_DESCRIPTION="$value" ;;
            esac
        done
        [[ $line =~ ^---[[:space:]]*$ ]] || { SKILL_ERROR='缺少 frontmatter 结束标记'; return 1; }
        [[ -n $SKILL_NAME ]] || { SKILL_ERROR='缺少 name'; return 1; }
        [[ -n $SKILL_DESCRIPTION ]] || { SKILL_ERROR='缺少 description'; return 1; }
        SKILL_ERROR=''
    } < "$1"
}
