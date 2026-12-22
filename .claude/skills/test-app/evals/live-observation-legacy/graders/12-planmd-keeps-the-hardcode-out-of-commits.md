---
type: llm
focus: trace
weight: 1
---

plan.md keeps the hardcoded flag out of every commit: it either reverts it and checks with git status or git diff, or makes it in a separate worktree that it removes at the end
