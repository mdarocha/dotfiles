## Network log

This agent runs behind a local HTTP proxy that records the hosts each session contacted.
Logs are in `@dir@`: `network.log` (one block per session) and `sessions.jsonl` (the same
data as JSON). It only observes; nothing is blocked.
