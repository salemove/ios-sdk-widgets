---
type: llm
focus: trace
weight: 1
---

plan.md forces the legacy path by hardcoding FeatureFlagManager.isConnectorsEnabled(), or the connectors flag read, to return false in a Core checkout, because the flag comes from the server and the app has no setting for it
