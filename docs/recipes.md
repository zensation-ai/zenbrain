# Recipes

Short, copy-pasteable patterns. Each one is a few lines plus the reasoning behind it.

For complete runnable programs see [`examples/`](../examples); for the full surface see the
[API Reference](./api-reference.md). Everything below uses only exported API.

> **Node.js 22+** — every published package declares `engines.node >= 22` since `0.4.0`; `@zensation/adapter-sqlite`
> and `@zensation/mcp` need 22.14 or newer, on Node 23 23.6 or newer.

**On this page:** [1. Which layer](#1-which-layer-should-this-fact-go-to) · [2. `consolidate()`](#2-consolidate-on-a-schedule-or-on-demand) · [3. Review intervals](#3-tuning-review-intervals-for-your-use-case) · [4. Hebbian weights and your own score](#4-combining-hebbian-edge-weights-with-your-own-relevance-score) · [5. Facts that must not fade](#5-domain-specific-facts-that-must-not-fade) · [6. Keep memories across restarts](#6-keep-memories-across-restarts)

---

## 1. Which layer should this fact go to?

`store()` defaults to `type: 'auto'`, which routes for you. Override it when you already know the
shape of what you are writing, because the three layers answer three different questions:

| Layer | Answers | Write it when |
|---|---|---|
| `semantic` | *What is true?* | The statement stays true independently of when it was learned |
| `episodic` | *What happened?* | The event, its time, and its context are the point |
| `procedural` | *How is this done?* | You have an ordered sequence that can be replayed |

```ts prelude=memory
// A fact: true regardless of when it was said
await memory.store('The production database is eu-central-1', { type: 'fact' });

// An event: the timestamp and context carry the meaning
await memory.store('Deploy 4.2 failed on the migration step', {
  type: 'episode',
  context: 'work',
});

// A procedure: the steps ARE the content
await memory.store('Roll back a failed migration', {
  type: 'procedure',
  steps: ['Stop writers', 'Restore snapshot', 'Replay WAL', 'Re-enable writers'],
  tools: ['psql', 'pg_restore'],
  outcome: 'Database back at the pre-deploy state',
});
```

**Rule of thumb:** if you would still write the sentence a year from now without changing a word,
it is semantic. If it needs "on Tuesday" to make sense, it is episodic.

When in doubt, leave `type: 'auto'`. A wrong explicit type is worse than letting the router decide.

---

## 2. `consolidate()` on a schedule or on demand?

`consolidate()` promotes emotionally significant episodes (weight above 0.5, among the 100 most
recent) into semantic facts, each episode once, and decays working memory. It deletes nothing from
long-term memory, so `pruned` is always 0. It returns what it did:

```ts prelude=memory
const { promoted, decayed, pruned } = await memory.consolidate();
```

It is modelled on sleep consolidation, so the useful mental picture is the same: run it **between**
sessions, not during one.

```ts prelude=memory
// Scheduled: a long-running assistant, consolidating while nobody is talking to it
setInterval(() => void memory.consolidate(), 60 * 60 * 1000); // hourly

// On demand: a request-scoped worker, consolidating at the end of a conversation
async function endSession() {
  const result = await memory.consolidate();
  await memory.close();
  return result;
}
```

**Pick scheduled** when the process outlives individual conversations and idle time exists.
**Pick on demand** when the process is short-lived. A serverless handler that never consolidates loses
nothing it stored — `store()` writes at once — but its emotional episodes never become facts, and its
working memory ends with the process either way.

⚠️ Do not call it inside a turn to "make the agent smarter mid-conversation". Promotion changes what
`recall()` returns — a new fact joins the results — so a mid-turn call can move the ground under a reply
that is already half-written. Decay touches only working memory, which the default `recall()` does not
search. `decay()` alone is cheaper if all you want is to expire stale working-memory slots:

```ts prelude=memory
const { removed } = memory.decay(); // synchronous, no promotion
```

---

## 3. Tuning review intervals for your use case

`scheduleNextReview()` takes the retention you want to hold at the moment of review. The default is
`TARGET_RETENTION` (0.9): review just before there is a 10 % chance of having forgotten.

```ts prelude=fsrs-state
import { scheduleNextReview, TARGET_RETENTION } from '@zensation/algorithms';

// Default: review at 90 % predicted retention
state.nextReview = scheduleNextReview(state);

// Support bot: a wrong answer is expensive, so review earlier and more often
state.nextReview = scheduleNextReview(state, 0.95);

// Long-running personal assistant: tolerate more forgetting, review far less
state.nextReview = scheduleNextReview(state, 0.8);
```

**Higher target ⇒ shorter intervals ⇒ more reviews.** The trade is review cost against error rate,
and it is genuinely a trade: pushing toward 0.99 produces a review queue nobody works through, which
is worse than 0.9 honestly maintained.

Reviews go through the coordinator, so you rarely touch FSRS-style state by hand:

```ts prelude=memory,ask-user
const due = await memory.getReviewQueue(10);
for (const item of due) {
  const grade = await askUser(item.content); // integer 1..5: 1-2 forgotten, 3-5 recalled
  await memory.recordReview(item.id, grade);
}
```

---

## 4. Combining Hebbian edge weights with your own relevance score

`recall()` already scores results. When you have domain knowledge it cannot have — a support ticket
is more relevant while its ticket is open — blend rather than replace, and keep the two factors
visible:

```ts prelude=memory,hebbian-blend
import { getImportance, hebbianUpdateTwoFactor, type TwoFactorEdge } from '@zensation/algorithms';

// Co-activation strengthens the edge; variance shrinks as it matures
edge = hebbianUpdateTwoFactor(edge, tagScore, activationProduct);

const results = await memory.recall('deployment problems', { limit: 20 });

const ranked = results
  .map(r => {
    const edge = edges.get(r.content);
    // getImportance() = 1 / variance: high for edges seen often and consistently
    const hebbian = edge ? Math.min(getImportance(edge) / 10, 1) : 0;
    return { ...r, blended: 0.6 * r.score + 0.3 * hebbian + 0.1 * myDomainScore(r) };
  })
  .sort((a, b) => b.blended - a.blended)
  .slice(0, 5);
```

**Why `getImportance()` and not `edge.weight`:** weight says how strong the association is, variance
says how *settled* it is. A brand-new edge can reach a high weight from a single coincidence;
importance (`1 / variance`) only rises once the association has survived repetition. Ranking on
weight alone surfaces flukes.

**Keep the coefficients summing to 1** and keep `r.score` dominant. If your own term outweighs it,
you have built a retrieval system and are using this one as a cache.

---

## 5. Domain-specific facts that must not fade

An emotional weight given for a fact stretches its FSRS-style schedule: since 0.6.0,
`store(content, { type: 'fact', emotionalWeight })` multiplies the fact's starting stability by
`1 + emotionalWeight` — 7 at weight 0, 14 at weight 1 — so its first review comes later (after about
0.105 × stability days: ≈ 0.7 and ≈ 1.5). The
weight acts once, when the fact is created, through the FSRS-style state the fact keeps; it is not stored
with the fact. The automatic tagger reads language, so it cannot know that in your domain "allergy"
outranks any word with an exclamation mark:

```ts prelude=content,memory
import { tagEmotion, computeEmotionalWeight } from '@zensation/algorithms';

const CRITICAL = /\b(allergy|contraindicat|dosage|safety)\b/i;

function weightFor(content: string): number {
  const { consolidationWeight } = computeEmotionalWeight(tagEmotion(content));
  // Domain override: floor critical facts near the top of the range
  return CRITICAL.test(content) ? Math.max(consolidationWeight, 0.9) : consolidationWeight;
}

// A fact, scheduled further out the more critical it is
await memory.store(content, { type: 'fact', emotionalWeight: weightFor(content) });
```

Pass `type: 'fact'`: with automatic routing a weight above 0.5 makes the content an episode, and a
weight the coordinator detects itself does not change a fact's schedule — only one you pass does.
Without the coordinator, `initFromDecayClass('normal_decay', 1 + weight)` from
`@zensation/algorithms` gives the same starting state.

⚠️ **Use a floor, not a constant.** Writing `emotionalWeight: 1.0` for every domain hit gives every
critical fact the same schedule: if everything is critical, the schedule can no longer tell the most
critical facts from the rest. `Math.max()` keeps the tagger's ordering inside the protected set.

**Do not use this to pin marketing copy.** The mechanism models why emotionally significant events
consolidate faster; spending it on material that merely *should* be seen means the signal no longer
means anything when a genuinely important fact arrives.

---

## 6. Keep memories across restarts

`createMemoryAdapter()` keeps memories inside the process, and they end with it. To find a note again in
the next run, give `@zensation/adapter-sqlite` a file. It needs Node.js 22.14 or newer (see the note at the
top and the `0.4.0` row of the [compatibility history](./ROADMAP.md#compatibility-history)).

In an empty folder:

```bash
npm init -y
npm install @zensation/core @zensation/adapter-sqlite
```

```js
// store.mjs: the first run writes one note to memory.db
import { MemoryCoordinator } from '@zensation/core';
import { createFileAdapter } from '@zensation/adapter-sqlite';

const memory = new MemoryCoordinator({ storage: createFileAdapter('memory.db') });
await memory.store('Project Nordlicht: the acceptance test is on Thursday.');
await memory.close();
```

```js
// recall.mjs: a later run in a new process, on the same file
import { MemoryCoordinator } from '@zensation/core';
import { createFileAdapter } from '@zensation/adapter-sqlite';

const memory = new MemoryCoordinator({ storage: createFileAdapter(process.argv[2] ?? 'memory.db') });
for (const r of await memory.recall('Nordlicht acceptance test')) {
  console.log(r.layer, r.score.toFixed(2), r.content);
}
await memory.close();
```

```bash
node store.mjs
node recall.mjs            # semantic 0.80 Project Nordlicht: the acceptance test is on Thursday.
node recall.mjs empty.db   # prints nothing: a fresh file holds no memories
```

The third call is the counter-check: the same program, pointed at a file that never saw the note, finds
nothing. Put `createMemoryAdapter()` into `recall.mjs` instead and the later run finds nothing either,
because the first run's memories ended with its process. No API key is involved: without an embedding
provider, `recall()` matches words, so the query has to share words with the note.

Checked on 8 December 2026 with `@zensation/core` 0.7.0, `@zensation/adapter-sqlite` 0.2.9 and
Node 22.23.3, each command in its own process.

A star on the repository keeps this recipe easy to find again.

---

## See also

- [`examples/`](../examples) — complete runnable integrations (LangChain, CrewAI, Vercel AI SDK,
  LlamaIndex.TS, Mastra, plain Claude)
- [Architecture](./architecture.md) — how the seven layers relate
- [API Reference](./api-reference.md) — every exported symbol
- [FAQ](./FAQ.md)
