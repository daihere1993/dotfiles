# Independent review in Orca

Use the installed orca-cli skill to resolve the executable and read its current guide. Check local help before using the examples below. Confirm the caller and current workspace from live session metadata. Do not guess from a focused tab or branch name.

- Launch a fresh agent in the verified current checkout with `agent launch --agent <provider> --prompt "<brief>" --json`. Include the exact working directory even for a nested folder. Never create a worktree. Inspect the launch receipt for surface, target and prompt delivery. Resolve uncertain launches before retrying.
- Ask for the report as the final reply. Keep the returned chat session ID or terminal handle and resolve the matching Orca agent ID via `agent list --json`. Use `agent read <id> --json` to retrieve the completed response. Check identity and turn, especially after a clear or restart.

## Continue in the reviewer’s tab

- Include the caller’s return address in the review brief. Retain the reviewer’s Orca session ID alongside the chat ID or terminal handle. Recheck identity, workspace and report history before sending FIX. A cleared session may reuse a handle or chat ID.
- For a terminal, send the filled-in FIX brief with `orchestration send --to <terminal-handle> --subject "FIX approved findings" --body "<brief and reply instructions>" --json`. Record the returned message ID. Never type into the terminal.
- The terminal receives a notification. The reviewer runs the indicated `orchestration check`, checks the sender and FIX scope, then executes the approved work in that turn. Ask it to reply with `orchestration reply --id <incoming-message-id> --body "Request <incoming-message-id>: <result>" --json` using the ID from the incoming message in both places. The inbox summary may omit the parent ID. Include the result in the final response as well.
- For a chat with tracked turns, use `agent send <id> "<FIX brief>" --json`, wait by request ID with `agent wait`, then read the matching response with `agent read`. Otherwise use the mailbox procedure with `orca_session_id:<chat-id>`.
- Match mailbox replies to the request ID and sender using `orchestration check --peek --json`. A delivery receipt or read acknowledgment does not prove completion. If missing, inspect the request and matching turn before retrying. If the reviewer finished but omitted the reply, request the result only. If it only acknowledged the message or cited the review phase, follow the same-session clarification rule in SKILL.md. Report inaccessible sessions or incomplete results.
