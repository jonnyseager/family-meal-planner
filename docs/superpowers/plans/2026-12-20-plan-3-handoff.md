# Plan 3 handoff (20 Dec 2026)

Plan: `docs/superpowers/plans/2026-12-20-plan-3-ios-foundation.md`. Execution: subagent-driven, approved by Jonny. Branch: `claude/charming-ride-n7dety`.

## Done
- Task 1 complete and reviewed clean (commit 65379c3). `finish_setup` RPC and its SQL test, applied to the `ios-dev` branch only.
- Supabase branch `ios-dev` created 20 Dec with Jonny's "proceed" (about $10 a month). Ref `pampszandpdnxmcklwul`, parent `bzgjdldjfyrcyeudonvs`. Delete at the end of Plan 7.
  - URL: `https://pampszandpdnxmcklwul.supabase.co`
  - Publishable key (public): `sb_publishable_lcD0a-r8jpdNEEVyZU5Hog_Ua1bX2Qj`
- Production is untouched. `20261220000100_finish_setup.sql` goes to production only after Jonny says "proceed" (Task 10 step 7).

## Next: Task 2 onwards, on the Mac

## Rulings already made
- R1: xcconfigs use the `sb_publishable_` key, not the legacy anon JWT.
- R2: the `onPerson` test compares the returned static or a resolved UIColor in a fixed trait, not dynamic `Color` equality.
- R3: live-test users are created and deleted on `ios-dev` by the controller and passed to tests through env vars. The app target has no password sign-in.

## Deferred minors from the Task 1 review
- Constraint failures come back as raw Postgres errors. The Swift side maps them to `ServiceError.unexpected`.
- `finish_setup_test.sql` has a dead `n := null`. Untested paths: `no_auth`, negative `p_me`.
