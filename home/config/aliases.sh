# shellcheck shell=bash
alias ..='cd ..'
alias add='git add .'
alias gb='git branch'
alias gs='git status'
alias gl='git log --oneline --graph --decorate -20'
alias push='git push'
alias pull='git pull'
# Explicit opt-in only. Never use these shortcuts in automation.
alias cc='claude --dangerously-skip-permissions'
alias co='codex --dangerously-bypass-approvals-and-sandbox'
alias cow='codex --dangerously-bypass-approvals-and-sandbox --worktree'
