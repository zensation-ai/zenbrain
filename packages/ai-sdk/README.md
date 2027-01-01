# @zensation/ai-sdk

**Status: early release.** The option shape may still change before 1.0. The memory
layers underneath are those of the open library the
[ZenBrain paper](https://arxiv.org/abs/2604.23878v4) describes.

ZenBrain as [Vercel AI SDK](https://ai-sdk.dev) middleware. Recall what is relevant before
the model call, store the turn after it. Works with any provider the AI SDK supports,
because it never touches the provider.

```bash
npm install @zensation/ai-sdk @zensation/core @zensation/adapter-sqlite ai @ai-sdk/openai
```

This package is ESM. `require()` loads it on Node 22.12 and later; on Node 22.0–22.11, use `import`.
`@zensation/adapter-sqlite`, which the example uses, needs Node 22.14 or newer (on Node 23, 23.6 or newer).

```typescript
import { generateText, wrapLanguageModel } from 'ai';
import { openai } from '@ai-sdk/openai';
import { MemoryCoordinator } from '@zensation/core';
import { SqliteAdapter } from '@zensation/adapter-sqlite';
import { zenbrainMemory } from '@zensation/ai-sdk';

const coordinator = new MemoryCoordinator({
  storage: new SqliteAdapter({ filename: './memory.db' }),
});

const model = wrapLanguageModel({
  model: openai('gpt-5'),
  middleware: zenbrainMemory({ coordinator }),
});

await generateText({ model, prompt: 'Anna moved to Hamburg in March.' });

// A later call, possibly days later, in a different process:
const { text } = await generateText({ model, prompt: 'Where does Anna live?' });
```

Between the two calls nothing was passed by hand. The second prompt arrives at the model
with a system message in front of it:

```
Relevant memories from earlier sessions:
- Anna moved to Hamburg in March.
```

## Zero runtime dependencies

The middleware is a plain object; `wrapLanguageModel` is called by you. Nothing here is
imported from `ai` at runtime — only its types are. So this package has **no runtime
dependencies**; its peers `ai`, `@ai-sdk/provider` and `@zensation/core` are the packages your
application already uses (npm 7 and later installs a peer that is missing):

| Package | Runtime dependencies |
|---|--:|
| `@zensation/ai-sdk` | **0** |
| `@zensation/core` | 1 (`@zensation/algorithms`) |
| `@zensation/algorithms` | **0** |

That table is [checked in CI on every push](https://github.com/zensation-ai/zenbrain/blob/main/scripts/verify-zero-dependencies.sh)
against the packed tarballs rather than the source tree.

## Options

```typescript prelude=ai-sdk-page
zenbrainMemory({
  coordinator,                     // required — you own its lifecycle

  recall: {                        // or false to switch searching off
    limit: 5,                      // how many memories to inject
    layers: ['semantic', 'core'],  // which layers to search
    minConfidence: 0.6,            // drop anything below this
    minScore: 0.1,                 // default: above 0; with an embedding provider, for example 0.2;
                                   // without one, lexical scores are lower
  },

  store: {                         // or false to switch writing off
    user: true,                    // store the user's message (default)
    assistant: false,              // store the reply too (default off)
    context: 'work',               // a label, kept with episodes only; recall does not filter by it
  },

  header: 'Relevant memories from earlier sessions:',
  role: 'system',                  // or 'user': see "Four defaults worth knowing"

  onError: (err, phase) => console.warn(`[zenbrain] ${phase} failed`, err),
});
```

### Four defaults worth knowing

**Only memories scoring above 0 are injected.** When nothing stored matches the message,
recall falls back to recent episodes and facts, or the most successful procedures, at score 0,
so that a direct `recall()` is never empty for a reason you cannot see. The middleware leaves
those out: without an embedding provider, a question about the capital of France gets no
"relevant memories" about your bicycle. With an embedding provider, any positive similarity
scores above 0, so set `recall.minScore` for a real bar (scores run from 0 to 1, see the
[API reference](https://github.com/zensation-ai/zenbrain/blob/main/docs/api-reference.md));
`minScore: 0` injects the fallbacks too, as releases before 0.4.0 did. This needs
`@zensation/core` 0.6.0 or later, where every layer scores 0 to 1.

**Memories arrive as a system message.** That is the strongest place in the prompt, and it
is also why it needs a decision: whatever a user once said comes back with system authority
when it is recalled. If text you do not trust can reach memory, pass `role: 'user'`. The
memories then travel as a user message directly before the latest user turn, as context
rather than instruction. `store.shouldStore` keeps such turns out of memory in the first place.

**Replies are not stored by default.** A model's answer is derived from the question and
cheap to regenerate; storing both sides doubles the volume and fills semantic memory with
your own model's phrasing. Turn it on with `store: { assistant: true }` when the answer
carries information the question does not.

**Failures are swallowed.** If recall or store throws, the call goes through anyway,
unmodified. A memory layer that breaks a chat is worse than one that forgets. Pass
`onError` to see what is being hidden — without it, failures are silent by design. With
`@zensation/core` 0.7.0 or later, a recall that cannot read the storage throws (an
`AggregateError`) instead of finding nothing, so `onError` sees it.

## Where the memory lands

Routing on store is automatic, first match wins: content starting with "How to", "Step 1" or
"Steps:", or containing "workflow:", "recipe:", "procedure:", "instructions:" or "step-by-step",
makes a procedure; an emotional weight above 0.5 an episode; anything else a semantic fact. The
weight is detected from the text by keywords, and most clearly emotional texts stay below 0.5, so a
turn the middleware stores rarely becomes an episode; to store one, call
`coordinator.store(text, { emotionalWeight })` yourself. A plain narrated event with little emotion
is a fact, and a numbered list without such wording is too. Which layer a memory lands in decides how it
is searched; when you consolidate, episodes with an emotional weight above 0.5, among the
100 most recent, become facts. The seven layers and the algorithms behind them are documented in the
[main README](https://github.com/zensation-ai/zenbrain#readme).

Consolidation does not run on its own. Call `coordinator.consolidate()` on a schedule that
suits your application.

## What this release does not do

- **No embedding provider is configured unless you pass one.** Recall then ranks
  lexically rather than semantically: folded token overlap, rarer words weighted higher,
  a bonus for an adjacent phrase, over the most recent 500 episodes and facts. It matches
  wording, not meaning — synonyms need an `EmbeddingProvider`.
- **Streaming stores on flush.** The turn is written once the stream completes. A stream
  aborted through `abortSignal` stores the user's turn but not the partial reply; a stream
  that errors for any other reason stores nothing. A provider that reports a failure as an
  `error` part and then ends the stream normally is stored like a finished one.
- **Core blocks are not filtered by match.** With the default `core: 'always'` every core
  block scores 0.5 or more, passes the default filter and competes for `limit`; pass
  `recall: { core: 'matching' }` to inject only blocks that share a word with the message.
- **`store.context` is a label, not a filter.** It is kept with episodes only, and recall
  does not look at it: an episode stored under `work` also comes back for a middleware whose
  `context` is `personal`, and the injected line does not say where it came from. To keep two
  domains apart, give each its own coordinator with its own storage.
- **Only text is read.** File and tool parts of a message are ignored when building the
  recall query and when storing.
- **One recall per model call.** There is no re-retrieval mid-generation. With tools, the AI SDK
  calls the model once per step; each step recalls with the user's last message, so every step
  has the memories, and the user's turn is stored once, after the first step. From the second
  step on, what the call stored (the turn, and replies when they are stored) is left out of the
  memories by the ids `store()` returned, also when it comes back in another form, such as a
  procedure's trigger, steps and outcome; the recall asks for that many more, so `limit`
  memories still come in when there are enough, and an earlier memory with the same words
  stays. That works within one middleware instance in one process. An instance keeps a record
  for each of its last 100 turns, also for a turn without tool steps, until newer turns push it
  out; a follow-up step whose record is gone falls back as well. A follow-up step that
  another instance or process runs, as when the result of a client-side tool comes as a request
  of its own, falls back to leaving out a memory whose text is exactly the user's message: a
  turn stored as a procedure comes back in another form and is not left out, and an earlier
  memory with the same words is. Two calls running at the same time with exactly the same user message share what the
  middleware keeps for it: in a follow-up step one of them can then miss a memory the other
  stored, or get back what it stored itself. A first model call whose prompt already has tool
  results after the user's last message, for instance results the application added itself,
  counts as a follow-up step too, so the user's turn is not stored for it.

## Streaming

`streamText` works the same way and passes the stream through untouched:

```typescript prelude=ai-sdk-page
const result = streamText({
  model: wrapLanguageModel({
    model: openai('gpt-5'),
    middleware: zenbrainMemory({ coordinator, store: { assistant: true } }),
  }),
  prompt: 'Which theme should I use?',
});

for await (const chunk of result.textStream) process.stdout.write(chunk);
```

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
