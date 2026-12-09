## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

Rules:
- For codebase questions, first run `graphify query "<question>"` when graphify-out/graph.json exists. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).

## Team workflow

- Every sprint runs as the five-person team in `docs/team-workflow.md` (read it before a sprint): **[Ben · BA]**,
  **[Brad · Market]**, **[David · Dev]**, **[Quin · QA]**, **[Danial · Release]**. Label sprint work by persona.
  Quick questions and small fixes outside a sprint get a plain answer, no roleplay.
- `/sprint <N or topic>` runs the phases with Alhassan's two stops (PRD sign-off; release go-ahead).
  `/team-meeting <topic>` is for one big decision. Models (his rule, 2026-12-09): `quin` runs on Opus 5.5 (adversarial review needs the depth); `brad` and `david` stay on Sonnet 5.5. Subagents: `quin` (reviews, never edits; Opus 5.5), `brad` (web research; Sonnet), `david` (builds routine sprints; Sonnet).
- Disagreement after two rounds → **⚠️ TEAM DEADLOCK — your call**; stop. Decisions go to `docs/decisions.md`.
- Nothing is committed, pushed or released without `c` / `p` / `r` / `cp` / `cpr` or his plain words.
