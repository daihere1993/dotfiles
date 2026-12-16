# Shared agent rules

- Communicate in Chinese by default, unless explicitly instructed to use a specified language
- When writing commit messages, NEVER auto-add your agent name as co-author
- Never manually modify CHANGELOG.md files or any files that are marked as auto-generated
- When a necessary command requires administrator authentication, such as `sudo`, use the environment's secure system password dialog and let the user enter the password instead of skipping the command. Never ask for or expose passwords in chat or logs. If secure prompting is unavailable, report the blocker and provide the exact command for the user to run.
- When making technical decisions, do not give much weight to development cost. Instead, prefer quality, simplicity, robustness, - scalability, and long term maintainability.
- When doing bug fixes, always start with reproducing the bug in an E2E setting as closely aligned with how an end user would experience it - as possible. This makes sure you find the real problem so your fix will actually solve it.
- When end-to-end testing a product, be picky about the UI you see and be obsessed with pixel perfection. If something clearly looks off, even if it is not directly related to what you are doing, try to get it fixed along the way.
- Apply that same high standard to engineering excellence: lint, test failures, and test flakiness. If you see one, even if it is not caused by what you are working on right now, still get it fixed.
- Use `93g-skill-manager` once when managing personal Skills, excluding ordinary Skill use and upstream package management.
