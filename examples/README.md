# ZenBrain Examples

Seven runnable examples. Every file carries a detailed header comment explaining
the cognitive mechanism it demonstrates and the neuroscience behind it — this
page is the index and the run guide.

## The examples

| Example | What it demonstrates |
|---|---|
| [`basic-chatbot.ts`](basic-chatbot.ts) | Working Memory + Short-Term Memory giving a chatbot conversation context and task awareness. |
| [`with-claude.ts`](with-claude.ts) | ZenBrain's memory layers behind the Anthropic Claude API, for an assistant that remembers across conversations. |
| [`with-crewai.ts`](with-crewai.ts) | Multiple agents (Researcher, Writer, Reviewer) sharing Working Memory, with Hebbian learning strengthening connections between co-activated concepts. |
| [`with-langchain.ts`](with-langchain.ts) | ZenBrain as a memory backend for a LangChain agent: turns in ShortTermMemory, facts on an FSRS-style review schedule, emotional tagging for prioritisation. |
| [`with-llamaindex.ts`](with-llamaindex.ts) | ZenBrain's `MemoryCoordinator` as long-term memory for a LlamaIndex.TS agent — LlamaIndex keeps the short-term window, ZenBrain decides what outlives it. |
| [`with-mastra.ts`](with-mastra.ts) | ZenBrain's `MemoryCoordinator` behind a Mastra agent: a Processor records each turn, and the agent's instructions are rebuilt from what is currently recallable. |
| [`with-vercel-ai.ts`](with-vercel-ai.ts) | A memory-aware system prompt for the Vercel AI SDK `streamText` pattern, with facts filtered by the current retrievability of their FSRS-style state. |

## Running them

From the repository root:

```bash
npx tsx examples/basic-chatbot.ts
```

Any example runs the same way — swap the filename.

**Five of the seven run as-is**, on the workspace packages alone: `basic-chatbot`,
`with-claude`, `with-crewai` and `with-vercel-ai` on `@zensation/core` and
`@zensation/algorithms`, and `with-mastra` on `@zensation/core` and
`@zensation/adapter-sqlite` (Node 22 or newer, like every package here).

**Two need a third-party package installed first**, because they import a value
from it at runtime:

| Example | Install before running |
|---|---|
| `with-langchain.ts` | `@langchain/core` |
| `with-llamaindex.ts` | `@llamaindex/core` (its header also lists `llamaindex`) |

Without it the run stops immediately with `ERR_MODULE_NOT_FOUND`.

`with-mastra.ts` is the exception worth knowing: it imports `@mastra/core` with
`import type`, so the import disappears at runtime and the example runs without
Mastra installed. You only need the package to type-check it.

Each file repeats its own `npm install` line in the header comment — that line
is authoritative for the example you are about to run.

## No API keys required

**None of the seven makes a live model call.** Each one builds the prompt, the
memory state and the retrieval decision, then prints the result; the actual
provider call sits next to it, commented out (see the end of `with-claude.ts`).
No key is needed to run any of them. The `ANTHROPIC_API_KEY` line in
`with-claude.ts` applies only once you uncomment that call and wire it up.

## What CI runs

The CI workflow type-checks all seven examples, strict, against the built packages:

```bash
npx tsc -p examples
```

The three third-party SDKs are not installed for that: `examples/types/third-party.d.ts`
stands in for the members of LangChain, LlamaIndex and Mastra the examples use. So the check
covers every call into `@zensation/*`, not the third-party APIs themselves.

The main test matrix still runs `basic-chatbot.ts` on each supported Node version.
A separate Ubuntu job runs every `examples/*.ts` file with tsx on Node 22 on pull requests
and pushes to main. A failed example fails the job after the others have run.

To reproduce that job from the repository root on Node 22.14+ with Bash, first install
the two runtime SDKs and build the workspace packages in dependency order.
No model credentials are needed.

```bash
npm ci --ignore-scripts
npm install --prefix examples --no-save --ignore-scripts --package-lock=false @langchain/core@1.5.7 @llamaindex/core@0.6.22
npm run build --workspace @zensation/algorithms
npm run build --workspace @zensation/core
npm run build --workspace @zensation/adapter-sqlite
```

Then run the same smoke test as CI.

```bash
bash scripts/smoke-examples.sh
```
