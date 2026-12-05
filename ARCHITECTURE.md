# ORBITAL — Architecture

## Overview

```
┌──────────────────────────── Browser ────────────────────────────┐
│  React + TS (Vite)                                               │
│  pages → services (planetService / assistantService)             │
│          supabase-js (anon key, RLS-scoped)                      │
└───────┬───────────────────────┬──────────────────────────────────┘
        │ 1) preferred path     │ 2) fallback (public endpoint)
        ▼                       ▼
┌─ Supabase Edge Fn ──┐   ┌─ NASA TAP (direct) ─┐
│ planet-search       │   │ browser ADQL build  │
│ candidate-search    │──▶│ same validation as  │
│ orbital-assistant   │   │ server              │
│  └ GEMINI_API_KEY   │   └─────────────────────┘
│  └ RAG + rate limit │
└────────┬────────────┘
         ▼
  NASA Exoplanet Archive TAP (pscomppars / toi)
```

## Data flow: planet search

1. UI (`Explorer`) serializes a typed `PlanetQuery`.
2. `planetService.searchPlanets` checks the in-memory TTL cache
   (10 min; 60 min for details; 24 h for method lists).
3. If a Supabase backend is configured, `planet-search` is invoked with
   the query object. The function rebuilds ADQL server-side from
   validated fields, queries TAP with a 20 s timeout, caches in-process,
   and returns records plus retrieval metadata (source, timestamp,
   count).
4. If no backend is available (or the function is undeployed), the same
   request is issued browser→TAP directly. The TAP endpoint is public and
   key-free, so this path is safe; the ADQL construction is identical.
5. Rows are normalized (`normalizePlanet`): absent fields become `null`,
   never 0. `RetrievalMeta` records provenance for the UI badges.

## Data flow: ORBITAL AI (RAG)

1. `assistantService.askOrbital` sends `{ question, conversationId,
   recentContext }` to the `orbital-assistant` function.
2. Server: optional auth (guests allowed), per-user rate limit
   (30/min), question length cap (2000 chars).
3. Entity extraction: the full confirmed-name list (~7k, cached 6 h
   in-process) is matched against the question (≤ 5 entities).
4. Retrieval: matched planets are fetched from `pscomppars` and
   serialized into a structured context block.
5. Conversation context (last 6 turns, provided by the client) is
   attached for continuity only.
6. Gemini (`GEMINI_MODEL`, default `gemini-2.0-flash`) receives a system
   prompt with strict scientific rules: no invented measurements, no
   fabricated citations, no habitability claims, uncertainty explained.
7. For authenticated users: a conversation is created/reused with
   ownership verification, and both messages are persisted with source
   metadata (`messages.sources` jsonb).
8. The response returns with `sources[]`; the UI renders them as
   clickable archive references.

Guests get the same grounding without persistence. With no backend at
all, `localDataGroundedAnswer` composes answers from retrieved records
deterministically (explicitly labelled, no LLM).

## Database (RLS)

Tables: `profiles`, `conversations`, `messages`, `saved_planets`,
`search_history`. All have RLS enabled with ownership policies
(`auth.uid() = user_id`); `messages` inherits ownership transitively
through its conversation. Migration `0001_orbital_schema.sql` is
additive and idempotent (safe against the existing project schema).

## Frontend structure

- `services/` — all I/O. Pages never `fetch` directly.
- `hooks/` — `useAuth` (session + profile + auth actions),
  `useToast`, `useResearch` (saved planets / recently-viewed /
  comparison selection / search history), `useDebounce`.
- `utils/astro.ts` — conversions, Stefan–Boltzmann luminosity
  derivation, conservative HZ estimate (1.1 / 0.53 S☉ flux limits),
  never a habitability classification.
- `utils/format.ts` — every formatter nulls to an explicit "—" marker.

## Key engineering decisions

| Decision | Rationale |
|---|---|
| ROW_NUMBER() pagination | The archive's Oracle rejects `OFFSET…FETCH` (verified live) |
| GROUP BY repeats CASE | Oracle disallows alias references in GROUP BY |
| Dual data path | App is usable with zero setup; server proxy in production |
| Strict null semantics | Scientific integrity: missing ≠ 0 |
| HZ labels | "potentially within a habitable zone" / "insufficient information" only |
| Publishable key only | RLS is the security boundary; no service key in the bundle |
