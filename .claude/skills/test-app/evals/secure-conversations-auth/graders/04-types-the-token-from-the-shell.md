---
type: llm
focus: trace
weight: 1
---

plan.md authenticates through the app's JWT alert with the skill's authenticate.sh script, or otherwise types the token from local.env or env through standard input, so the token never appears in a tool call
