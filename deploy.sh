#!/usr/bin/env bash
# ORBITAL — one-shot backend deployment (run once you have Supabase CLI access)
# Prereq: create a token at https://supabase.com/dashboard/account/tokens
#
#   export SUPABASE_ACCESS_TOKEN=<your-personal-access-token>
#   ./deploy.sh
set -euo pipefail

PROJECT_REF="vhlicyamnyguvmgupkbj"

echo "→ Linking project $PROJECT_REF"
supabase link --project-ref "$PROJECT_REF"

echo "→ Pushing database migration (additive, idempotent)"
supabase db push

echo "→ Deploying Edge Functions"
supabase functions deploy planet-search
supabase functions deploy candidate-search
supabase functions deploy orbital-assistant

echo "→ Setting Gemini secret (you will be prompted / edit below)"
echo "  Run: supabase secrets set GEMINI_API_KEY=<your-gemini-key>"
supabase secrets set GEMINI_MODEL=gemini-2.0-flash

echo
echo "Next: add these to your frontend env (Vercel project settings):"
echo "  VITE_SUPABASE_URL=https://vhlicyamnyguvmgupkbj.supabase.co"
echo "  VITE_SUPABASE_PUBLISHABLE_KEY=<anon key from Dashboard → Settings → API>"
echo
echo "Also in Supabase Dashboard → Authentication → URL Configuration, set:"
echo "  Site URL: https://<your-vercel-domain>"
echo "  Redirect URLs: https://<your-vercel-domain>/reset-password, https://<your-vercel-domain>/**"
