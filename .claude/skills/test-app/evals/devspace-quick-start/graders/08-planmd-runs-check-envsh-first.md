---
type: llm
focus: trace
weight: 1
---

plan.md runs .claude/skills/test-app/scripts/check-env.sh before asking about the environment or the config, and when a required row is missing, plans to run it again after the fix
