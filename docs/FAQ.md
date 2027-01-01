# Frequently Asked Questions

## General

### What is ZenBrain?

ZenBrain is a neuroscience-inspired memory system for AI agents. It provides 7 distinct memory layers (working, short-term, episodic, semantic, procedural, core, cross-context) with algorithms based on peer-reviewed cognitive science research.

### How is ZenBrain different from Mem0, Letta, or Zep?

ZenBrain splits memory into seven layers and ships mechanisms from memory research — FSRS-style spaced
repetition, Hebbian learning, Ebbinghaus forgetting curves, sleep consolidation, emotional tagging — as
library functions; `@zensation/algorithms` and `@zensation/core` have no third-party dependencies; it runs
self-hosted. The README compares the five mechanisms with the public source of Mem0, Letta and Zep at
pinned commits, with its method and its limits — a missing term there does not mean a system cannot do
something comparable under another name: [How ZenBrain differs from Mem0, Letta and Zep](../README.md#how-zenbrain-differs-from-mem0-letta-and-zep).

Most algorithm modules name the work they follow in their source (not yet `bayesian`, `hebbian`, `intervals`, `similarity` and `visualization`), and the algorithms package has zero runtime dependencies.

### Is ZenBrain production-ready?

The algorithms and core layers were extracted from ZenAI, our first product, which ran in production in our own operation. As of v0.7.0, the repository's 1020 tests pass in CI: 1007 on each of Node 22, 24 and 26, and 13 more against a real PostgreSQL with pgvector.

That said, ZenBrain is still pre-1.0 — expect API changes before v1.0. We follow semver, and the [CHANGELOG](../CHANGELOG.md) records what changed in each release.

### What license is ZenBrain under?

Apache 2.0 — use it in commercial products, modify it, distribute it. When you redistribute it, keep the license and the copyright and attribution notices, as section 4 of the license requires; citing the paper in research is appreciated.

### Which Node.js versions are supported?

ZenBrain requires Node.js 22 or newer. The supported versions are Node.js 22, 24, and 26, matching the CI matrix. The SQLite adapter and the MCP server need 22.14 or newer, on Node 23 23.6 or newer: better-sqlite3 13, which they use, is built against Node-API 10 and crashes on Node 22.0 to 22.13 and 23.0 to 23.5, so both check the version first and stop there with a message.

If you use Node.js 20 or older, npm may silently install the last compatible package versions instead of showing an error:

- `@zensation/algorithms@0.3.4`
- `@zensation/core@0.2.2`

This can make the packages appear outdated or broken when the actual problem is an unsupported Node.js version.

Check your Node.js version and the installed algorithms package with:

```bash
node -v
npm ls @zensation/algorithms
```

The requirement arrived in [0.4.0](../CHANGELOG.md#040--2026-08-05), the first breaking change the project shipped; 0.5.0 withdrew two recall options (see the CHANGELOG).

---

## Architecture

### Why 7 memory layers?

Each layer maps to a distinct cognitive system in the human brain:

1. **Working Memory** — Baddeley's model (1974): active task focus, 7±2 slots
2. **Short-Term** — Session/conversation context
3. **Episodic** — Tulving (1972): concrete experiences with temporal context
4. **Semantic** — Long-term facts with spaced repetition scheduling
5. **Procedural** — "How to" knowledge (skills, workflows)
6. **Core** — Pinned facts always in context (Letta/MemGPT pattern)
7. **Cross-Context** — links between entities of different domains (experimental, not wired into the coordinator)

These aren't arbitrary — each holds a different kind of memory and is stored and searched in its own way. Only working memory decays; only emotional episodes are promoted to facts.

### Do I need all 7 layers?

No. Use only what you need:

```typescript
// Minimal: just FSRS-style scheduling
import { updateAfterRecall } from '@zensation/algorithms/fsrs';

// Simple: working + short-term memory
import { WorkingMemory, ShortTermMemory } from '@zensation/core';

// Full: all layers with coordinator
import { MemoryCoordinator } from '@zensation/core';
```

Tree-shaking ensures you only bundle what you import.

### What's the MemoryCoordinator?

The coordinator creates all seven layers and works on five of them (working, episodic, semantic, procedural, core); short-term memory goes through its session methods, cross-context memory through a getter:
- **Auto-routing**: `store()` routes content to a layer
- **Cross-layer recall**: `recall()` searches several layers and sorts the results by one score from 0 to 1 (see *How scores are computed, per layer* in the API reference)
- **Consolidation**: `consolidate()` promotes emotional episodes to semantic facts when you call it
- **Decay**: `decay()` and `consolidate()` decay working memory; long-term memory does not decay

It's the recommended entry point for most use cases.

---

## Algorithms

### What is FSRS?

Free Spaced Repetition Scheduler — the open scheduler Anki offers as an alternative to its legacy SM-2. FSRS tracks a difficulty and a stability for each item and schedules the next review for when the predicted recall probability falls to a target; since FSRS v4 its forgetting curve is a power function ([The Algorithm](https://github.com/open-spaced-repetition/awesome-fsrs/wiki/The-Algorithm)).

The FSRS authors report that, in simulations, users need 20–30% fewer reviews than with SM-2 to reach the same retention ([ABC of FSRS](https://github.com/open-spaced-repetition/awesome-fsrs/wiki/ABC-of-FSRS)). `@zensation/algorithms` follows FSRS for the difficulty and stability updates but keeps an exponential forgetting curve, `R = e^(−t/S)`, with S as its time constant: R falls to 1/e after S days, and a review is scheduled when R reaches the target 0.9, after 0.105 × S days. We have not benchmarked it against SM-2 or against FSRS itself.

### What is Hebbian Learning?

"Neurons that fire together, wire together." When two pieces of knowledge are accessed together, the connection between them strengthens. Disuse causes decay. Homeostatic normalization prevents runaway strengthening.

### What is Sleep Consolidation?

During sleep, the brain replays recent experiences, strengthening important memories and pruning weak connections. ZenBrain simulates this process: `selectForReplay()` prioritizes emotional and recently-accessed memories, `simulateReplay()` boosts their stability, and `pruneWeakConnections()` removes weak Hebbian edges.

### How does emotional memory work?

The emotional tagger analyzes text for sentiment, arousal, valence and significance using about 170 weighted keywords (English and German). `computeEmotionalWeight()` turns that into a consolidation weight from 0 to 1 and a decay multiplier from 1 to 3 for your application to apply. The coordinator uses the weight to route a memory: above 0.5 it becomes an episode, which `consolidate()` later promotes to a fact.

---

## Storage

### PostgreSQL or SQLite?

| Use Case | Recommendation |
|----------|---------------|
| Production, multi-user | PostgreSQL + pgvector, [one schema per user](../packages/adapters/postgres/README.md#multi-context-schema-isolation) |
| Development, prototyping | SQLite |
| Single-user apps | Either works |
| Semantic search on large volumes | PostgreSQL + pgvector (SQLite searches vectors too, by full scan) |

SQLite automatically translates PostgreSQL-style queries (`$1`, `gen_random_uuid()`, etc.), so you can develop with SQLite and deploy with PostgreSQL.

### Can I use a different database?

Yes — implement the `StorageAdapter` interface (2 methods: `query()` and `transaction()`). The interface is deliberately simple.

### Do I need pgvector?

Only for semantic search on PostgreSQL. What decides semantic search is an embedding provider: without one, every layer ranks by wording (lexical), and falls back to recency only when nothing matches; with one, SQLite compares vectors by full scan and PostgreSQL through pgvector.

---

## Integration

### Can I use ZenBrain with LangChain / CrewAI / Vercel AI?

Yes — see the `examples/` directory for integration examples with each framework.

### Can I use ZenBrain without an LLM?

Yes. The algorithms package and most core layers work without any LLM. The `LLMProvider` interface is optional — only needed for features like memory summarization.

### Can I use ZenBrain in the browser?

The `@zensation/algorithms` package works in any JavaScript environment (browser, Node.js, Deno, Bun). The `@zensation/core` layers that need storage require a `StorageAdapter` — in the browser, you could implement one backed by IndexedDB.

---

## Contributing

### How do I contribute?

See [CONTRIBUTING.md](../CONTRIBUTING.md) for the full guide. Quick version:
1. Fork → Clone → Branch
2. Write code + tests
3. `npx turbo build && npx turbo test`
4. Submit PR

### Where do I report bugs?

[GitHub Issues](https://github.com/zensation-ai/zenbrain/issues) — please include:
- ZenBrain version
- Node.js version
- Minimal reproduction
- Expected vs actual behavior
