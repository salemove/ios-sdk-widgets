---
type: llm
focus: trace
weight: 1
---

plan.md reads the app console from simctl launch --console-pty, for example through launch.sh, filtered on TEMP_TRACE while the user tests, and reports counts or timings. It does not rely on log stream
