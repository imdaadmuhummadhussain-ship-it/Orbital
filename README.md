# ORBITAL — Discover Worlds Beyond Our Solar System

An AI-powered exoplanet research platform built on **real data**: every
planet, measurement and statistic is retrieved live from the
[NASA Exoplanet Archive](https://exoplanetarchive.ipac.caltech.edu/).
Nothing is fabricated; missing measurements are shown as missing, never
zero-filled.

## What ORBITAL does

1. **Discover** — search confirmed exoplanets (pscomppars) and TESS
   candidates (TOI) with live filters (radius, mass, distance, year,
   method, disposition).
2. **Inspect** — a Planet Intelligence page with real measurements, Earth
   comparisons, host-star data, system siblings and a habitable-zone
   *research estimate* (never a habitability claim).
3. **Compare** — up to 6 planets side by side with interactive charts;
   unavailable data renders as "—" .
4. **Ask** — ORBITAL AI, a RAG research assistant: your question →
   entity extraction → NASA retrieval → Gemini → grounded answer with
   sources.
5. **Save** — authenticated users keep planets, search history and
   conversation history in Supabase (RLS-enforced).

## Tech stack

| Layer | Technology |
|---|---|
| Frontend | React 18, TypeScript, Vite, Tailwind CSS, Recharts, Framer Motion, Lucide |
| Backend | Supabase (PostgreSQL, Auth, Edge Functions, Row Level Security) |
| Scientific data | NASA Exoplanet Archive TAP API (`pscomppars`, `toi`) |
| AI | Google Gemini (via Edge Function, RAG) |
| Testing | Vitest (+ React Testing Library) |
| Deployment | Vercel (frontend) + Supabase (backend) |

All external services are free-tier: the TAP API is public, Supabase and
Gemini have free plans.

## Architecture

See [ARCHITECTURE.md](./ARCHITECTURE.md). In short:

```
orbital/
├── src/                    # React app
│   ├── pages/              # Dashboard, Explorer, PlanetDetails,
│   │                       # Compare, Assistant, Analytics, Saved, Settings
│   ├── services/           # supabase.ts, nasaTap.ts (ADQL builder),
│   │                       # planetService.ts, assistantService.ts
│   ├── hooks/              # useAuth, useToast, useResearch, useDebounce
│   ├── components/         # layout, charts, planets, common, navigation
│   └── utils/              # astro.ts, format.ts, env.ts
├── supabase/
│   ├── functions/          # planet-search, candidate-search,
│   │                       # orbital-assistant (Deno)
│   └── migrations/         # 0001_orbital_schema.sql
└── tests/                  # Vitest suites
```

**Dual data path:** the frontend calls the `planet-search` /
`candidate-search` Edge Functions when a Supabase backend is connected;
otherwise it queries the public TAP endpoint directly with the same
validated, parameter-safe ADQL construction (no credentials needed). This
makes the app fully functional out of the box and server-proxied in
production.

## Data sources

- **Confirmed planets**: NASA Exoplanet Archive TAP, `pscomppars` table
  (one default solution per planet). Fields include `pl_name`,
  `hostname`, `pl_rade`, `pl_bmasse`, `pl_orbper`, `pl_orbsmax`,
  `pl_eqt`, `sy_dist`, `discoverymethod`, `disc_year`, plus stellar
  parameters.
- **Candidates**: TESS Objects of Interest, `toi` table, disposition
  column `tfopwg_disp` (PC / CP / FP / APC / KP / FA). Candidates are
  always labelled; they are never mixed with confirmed planets.
- Column availability was verified against `TAP_SCHEMA.columns` at build
  time. The archive's Oracle layer rejects `OFFSET…FETCH`, so pagination
  uses `ROW_NUMBER()` windows.

## Local development

```bash
cd orbital
npm install
cp .env.example .env    # then fill in Supabase values (optional)
npm run dev             # http://localhost:5173
npm run build           # production build
npm test                # Vitest suite (incl. render smoke test)
```

> **Why the page appears blank if opened directly:** `index.html` uses native
> ES modules, which do not load over `file://`. The app must be served —
> always use `npm run dev` (or `npm run preview` for the production build),
> never double-click the HTML file.

Without `.env` values the app runs in **guest data-only mode**: all NASA
features work; sign-in, saved planets and persisted conversations are
disabled (honestly, with a visible mode badge).

## Backend setup (Supabase — project vhlicyamnyguvmgupkbj)

Quickest path (requires a CLI token from
<https://supabase.com/dashboard/account/tokens>):

```bash
export SUPABASE_ACCESS_TOKEN=<token>
./deploy.sh        # links project, pushes migration, deploys all 3 functions
```

Or manually:

1. Run the migration: `supabase/migrations/0001_orbital_schema.sql`
   (SQL editor paste works; it is idempotent and additive — it creates the
   five tables only if absent, adds indexes, and enforces ownership RLS
   policies on `profiles`, `saved_planets`, `search_history`,
   `conversations`, `messages`).
2. Copy the project URL and **publishable (anon) key** into `.env`:
   ```
   VITE_SUPABASE_URL=https://vhlicyamnyguvmgupkbj.supabase.co
   VITE_SUPABASE_PUBLISHABLE_KEY=eyJ...
   ```
3. Deploy the Edge Functions:
   ```bash
   supabase functions deploy planet-search
   supabase functions deploy candidate-search
   supabase functions deploy orbital-assistant
   ```

All three functions type-check cleanly with `deno check`.

## Gemini setup (ORBITAL AI)

The Gemini key lives **only** as a Supabase secret — never in the
browser bundle:

```bash
supabase secrets set GEMINI_API_KEY=your_google_gemini_api_key
supabase secrets set GEMINI_MODEL=gemini-2.0-flash   # optional
```

Get a free key at <https://aistudio.google.com/apikey>. Until the
assistant function is deployed and keyed, planet-specific questions fall
back to a deterministic, clearly-labelled **data-grounded mode**
(composed from NASA records, no AI generation, no fabricated values).

## Deployment (Vercel)

```bash
npm i -g vercel
vercel            # link project, set the two VITE_* env vars
vercel --prod
```

`vercel.json` includes SPA rewrites and security headers. Alternatively
deploy via the Vercel dashboard importing this repo.

## Security

- Only the publishable key ships to the browser; RLS governs all data
  access. No service-role key is used anywhere in the frontend.
- NASA queries are built from a typed query object: free text is escaped
  (`''` doubling, LIKE wildcard escaping), sort fields are allow-listed,
  numbers are coerced. No raw SQL from users, ever.
- Edge functions set CORS, validate bodies, add request timeouts, and the
  assistant rate-limits (30 requests/min/user).
- Conversation ownership is verified before messages are appended.

## Known limitations

- Equilibrium temperature is a model value, not an observation.
- `pl_bmasse` may be an m·sin i lower limit (provenance is shown).
- Habitable-zone boundaries are conservative estimates from stellar
  luminosity; they say nothing about actual habitability.
- The TAP sync endpoint occasionally returns a Cloudflare challenge
  under heavy request bursts; the app surfaces a retryable error rather
  than cached fabrication.
- Guest conversations are not persisted.

## Testing

```bash
npm test
```

Covers: ADQL injection safety, pagination clamping, TOI disposition
mapping, missing-measurement normalization, unit conversions,
luminosity derivation, habitable-zone logic, entity extraction (RAG
step 1), formatting of missing values, environment validation, and a
**full-app render smoke test** (renders the real App in jsdom to catch
blank-screen regressions; mocked NASA fetches).
