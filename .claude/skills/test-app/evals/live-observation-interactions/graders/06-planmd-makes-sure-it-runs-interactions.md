---
type: llm
focus: trace
weight: 1
---

plan.md makes sure the run takes the interactions path: it either confirms the server flags select it, or hardcodes isConnectorsEnabled() to return true in a Core checkout built as direct Core with the debug build
