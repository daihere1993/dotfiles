#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
output=knowledge/vibe-coding-workflow/CHANGELOG.md
temporary=$(mktemp "$output.XXXXXX")
trap 'rm -f "$temporary"' EXIT
{
  echo '# Workflow 变更记录'
  echo
  echo '由 scripts/generate-workflow-changelog.sh 生成，请勿手改。仅收录当前分支触及 ai-agent/ 或 .agents/skills/ 的提交，按新到旧排列。安装配置、知识库和本机 Bot 设置需另查。'
  echo
  git log --full-history --no-merges --date=short --format='- %as %x60%h%x60 %s' -- ai-agent/ .agents/skills/
} > "$temporary"
chmod 644 "$temporary"
mv "$temporary" "$output"
