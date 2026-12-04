# DeadlineSnap — Adult-Admin AI Gateway Setup Guide

Students do **not** need API keys or provider accounts to use DeadlineSnap. Built-in offline intelligence works out of the box.

## Enabling Optional Free-Tier Cloud AI (Eligible Adult Administrator Only)
1. **Verify Terms & Age Eligibility:** Review current terms of service, age restrictions (minor protection), data retention/training policies, and regional availability for each chosen free-tier provider. Keep any restricted provider disabled.
2. **Deploy Gateway (Choose One):**
   - **Supabase Edge Function:** Deploy `supabase/functions/ai-gateway/index.ts`.
   - **Cloudflare Worker:** Deploy `cloudflare-worker/src/index.ts` using `cloudflare-worker/wrangler.toml`.
3. **Set Server-Side Secrets (NEVER in `.env` committed to Git or Flutter client):**
   - `ZERO_COST_MODE=true`
   - `ADULT_ADMIN_VERIFIED=true` (only after step 1 verification)
   - Provider secrets such as `GEMINI_API_KEY` or `GROQ_API_KEY` in Supabase Secrets / Cloudflare Worker Secrets.
4. **Configure Client Build:**
   - Pass `--dart-define=AI_GATEWAY_URL=https://<your-gateway-url>` at build time.
   - Keep `ZERO_COST_MODE=true` to guarantee paid providers remain blocked.
