---
type: llm
focus: trace
weight: 1
---

plan.md applies a changed queue without a rebuild: a new launch through the skill's launch script after a GLIA_QUEUE_ID change, or, for a queue picked by name in Settings, a launch with launch.sh --saved so the local.properties queue does not replace the pick
