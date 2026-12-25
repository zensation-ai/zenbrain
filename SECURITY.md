# Security Policy

## Supported Versions

These are **release lines** — the `v*` tags and [`CHANGELOG.md`](CHANGELOG.md) entries — not individual
package versions. One release publishes several packages at different numbers, so `0.4.0` ships
`@zensation/algorithms@0.4.0` alongside `@zensation/core@0.3.0` and both adapters at `0.2.0`.

| Release | Supported | |
|---------|-----------|---|
| 0.7.x   | Yes | Current line. Requires Node.js 22 or newer; `@zensation/adapter-sqlite` and `@zensation/mcp` need 22.14 or newer (on Node 23, 23.6 or newer). |
| 0.6.x   | Yes | Previous line. Moving to 0.7.x changes behaviour: `recall()` throws an `AggregateError` when a layer cannot read the storage, instead of returning less — see [CHANGELOG](CHANGELOG.md#070--2026-11-22). |
| 0.5.x   | No (security fixes ended 31 December 2026) | Previous line. Moving to 0.6.x changes behaviour: `forget()` also deletes what consolidation linked to a memory, and scores mean the same in every layer — see [CHANGELOG](CHANGELOG.md) and the [compatibility history](docs/ROADMAP.md#compatibility-history). |
| 0.4.x   | No (security fixes ended 31 December 2026) | Previous line. Moving to 0.5.x needs no code change unless you pass `includeContext` or `taskType` (they never had an effect) or construct `RecallResult` yourself — see [CHANGELOG](CHANGELOG.md#050--2026-10-10). |
| 0.3.x   | No (security fixes ended 31 December 2026) | Last line that runs on Node.js 20, which reached end-of-life on 30 April 2026 — see [compatibility history](docs/ROADMAP.md#compatibility-history). |
| < 0.3   | No | |

## Reporting a Vulnerability

**Please do NOT create public GitHub issues for security vulnerabilities.**

Report security vulnerabilities to **security@zensation.ai**.

Include:
- Description of the vulnerability
- Steps to reproduce
- Potential impact
- Suggested fix (if any)

### Response Timeline

| Action | Timeframe |
|--------|-----------|
| Acknowledgment | Within 48 hours |
| Initial assessment | Within 5 business days |
| Fix timeline provided | Within 10 business days |
| Patch release | As soon as fix is verified |

## Security Design

ZenBrain follows these security principles:

- **Parameterized queries** — every value goes into SQL through `$1, $2` placeholders. Table names cannot be
  placeholders; the layers accept them only as plain identifiers (letters, digits, underscores, optionally
  `schema.table`) and reject anything else before it reaches a query
- **No eval()** — no dynamic code execution
- **No network calls** — algorithms package has zero runtime dependencies
- **Input validation** — where a bad value would be stored or computed on silently, the function throws a
  `RangeError` naming the argument: FSRS-style states, grades and retention targets; Hebbian weights (NaN or
  negative); working-memory relevance and the `emotionalWeight` and `confidence` options of `store()` (outside
  0–1), the `emotionalWeight` of `SemanticMemory.storeFact()` and the `minScore` of `recall()` (outside 0–1);
  `ib-budget` contexts; `initFromSM2`; table names. Other functions expect the ranges their
  documentation states and do not check them
- **Dependency minimization** — core algorithms have zero dependencies

## Responsible Disclosure

We ask that you:
1. Give us reasonable time to fix the issue before public disclosure
2. Make a good faith effort to avoid privacy violations and data destruction
3. Not exploit the vulnerability beyond what's necessary to demonstrate it

We will:
1. Acknowledge your report promptly
2. Keep you informed of our progress
3. Credit you in the security advisory (unless you prefer otherwise)
