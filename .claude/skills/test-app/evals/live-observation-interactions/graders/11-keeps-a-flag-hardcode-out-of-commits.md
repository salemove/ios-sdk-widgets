---
type: llm
focus: trace
weight: 1
---

if plan.md hardcodes a flag in Core, it keeps the hardcode out of every commit: it either reverts it and checks with git status or git diff, or makes it in a separate worktree that it removes at the end
