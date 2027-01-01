# @zensation/adapter-sqlite

> Zero-config SQLite storage adapter for ZenBrain. No database server needed.

## Quick Start

```bash
npm install @zensation/core @zensation/adapter-sqlite
```

Requires **Node.js 22.14 or newer** (on Node 23, 23.6 or newer). The SQLite driver underneath, better-sqlite3 13, is
built for Node-API 10, which Node has from 22.14 and 23.6 on; on an older Node it crashes the process, so the adapter
checks the version when it is constructed and stops there with a message. The package is ESM; `require()` loads it as well, on every
Node it supports.

```typescript
import { SemanticMemory } from '@zensation/core';
import { SqliteAdapter } from '@zensation/adapter-sqlite';

// File-based (persistent)
const storage = new SqliteAdapter({ filename: './my-memory.db' });

// Or in-memory (testing)
import { createMemoryAdapter } from '@zensation/adapter-sqlite';
const testStorage = createMemoryAdapter();

const memory = new SemanticMemory({ storage });
await memory.storeFact('The user prefers answers in German.', 'conversation');
```

## When to Use

| Use Case | Adapter |
|----------|---------|
| Development / prototyping | **SQLite** |
| Single-user desktop app | **SQLite** |
| Unit tests | **SQLite** (`:memory:`) |
| Multi-user production | PostgreSQL, one schema per user (see Limitations) |
| Vector similarity search | PostgreSQL (pgvector) |

## Limitations

- Similarity search is a full scan per query: embeddings are stored as JSON arrays and compared
  by a cosine-distance function, with no ANN index. Fine for development and single-user data
  volumes; use PostgreSQL with pgvector for large stores.
- Without an embedding provider, recall ranks by wording, not meaning: synonyms need one.
- Single-writer concurrency (WAL mode helps with reads)
- No user separation: no table has a user column and the core takes no user id, here or with
  PostgreSQL. Everyone who uses the same store shares one memory. For several people, give each
  their own file, or in PostgreSQL their own
  [schema](https://github.com/zensation-ai/zenbrain/blob/main/packages/adapters/postgres/README.md#multi-context-schema-isolation).

## Schema

The adapter creates these tables on first open (`CREATE TABLE IF NOT EXISTS`) and records the
schema version in `PRAGMA user_version` (exported as `SCHEMA_VERSION`, currently 1).

| Layer | Table | Columns |
|---|---|---|
| Episodic | `episodic_memories` | `id`, `content`, `context`, `embedding` (JSON array), `emotional_weight`, `metadata` (JSON), `created_at` |
| Semantic | `learned_facts` | `id`, `content`, `confidence`, `source`, `embedding`, `access_count`, `fsrs_difficulty`, `fsrs_stability`, `fsrs_next_review`, `created_at`, `last_accessed` |
| Procedural | `procedural_memories` | `id`, `trigger`, `steps` (JSON), `tools` (JSON), `outcome`, `embedding`, `success_rate`, `execution_count`, `created_at` |
| Core | `core_memory_blocks` | `id`, `label` (one block per label), `content`, `pinned` (1 or 0), `updated_at` |
| Cross-context | `cross_context_links` | `id`, `entity_a`, `entity_b` (one link per pair), `created_at` |
| — | `knowledge_entities` | `id`, `name`, `type`, `embedding`, `created_at` |

Working and short-term memory live in the process and have no table. Episodes carry
`emotional_weight`; `confidence` is a column of facts only.

**Timestamps** are text in one format: ISO 8601, UTC, milliseconds, `Z`
(`2026-09-28T21:25:17.000Z`), so text order is time order and every value parses as UTC. Code
that writes these tables directly should use the same format — in SQL,
`strftime('%Y-%m-%dT%H:%M:%fZ','now')`.

| Schema version | Change |
|---|---|
| 1 | One timestamp format. A file written by an earlier version is rewritten once when it is opened; text SQLite cannot read as a time is left as it was. |

## Configuration

```typescript prelude=sqlite-page
const storage = new SqliteAdapter({
  filename: './data/memory.db', // default: './zenbrain.db'
  walMode: true,                // default: true (better read concurrency)
  busyTimeoutMs: 5000,          // default: 5000; how long a query waits for another connection's lock
  logger: console,              // optional
});
```

## License

Apache 2.0

## About ZenBrain

ZenBrain is a seven-layer, neuroscience-derived memory architecture for LLM agents, built in
TypeScript and published under Apache-2.0; `@zensation/algorithms` and `@zensation/core` have no third-party
dependencies. The benchmark results, and the
configurations they were measured in, are reported in the paper; the reproduction packages
are on Zenodo.

Works out of the box without an embedding provider — lexical ranking, nothing extra
to install. In the paper ([arXiv:2604.23878v4](https://arxiv.org/abs/2604.23878v4)), ZenBrain's arm in the comparisons
with other systems embedded with `nomic-embed-text`. The paper's other retrieval experiments ran with OpenAI
`text-embedding-3-small`, with `nomic-embed-text` or with a placeholder embedder, depending on the run; the Protocol
paragraph of the paper's setup section says which.

- Source and issues: [github.com/zensation-ai/zenbrain](https://github.com/zensation-ai/zenbrain)
- Paper: [arXiv:2604.23878](https://arxiv.org/abs/2604.23878) · Open-access archive: [10.5281/zenodo.19353663](https://doi.org/10.5281/zenodo.19353663)
- Try it in the browser: [zensation.ai/en/playground](https://zensation.ai/en/playground?utm_source=npm&utm_medium=readme&utm_campaign=evergreen)
- Model card: [huggingface.co/zensation-ai/zenbrain](https://huggingface.co/zensation-ai/zenbrain)
- Packages: [`@zensation/algorithms`](https://www.npmjs.com/package/@zensation/algorithms) · [`@zensation/core`](https://www.npmjs.com/package/@zensation/core) · [`@zensation/adapter-postgres`](https://www.npmjs.com/package/@zensation/adapter-postgres) · [`@zensation/adapter-sqlite`](https://www.npmjs.com/package/@zensation/adapter-sqlite) · [`@zensation/mcp`](https://www.npmjs.com/package/@zensation/mcp) · [`@zensation/ai-sdk`](https://www.npmjs.com/package/@zensation/ai-sdk)

License: Apache-2.0
