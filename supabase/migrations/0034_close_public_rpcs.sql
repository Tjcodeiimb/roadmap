-- Close database functions to callers who shouldn't reach them.
--
-- Postgres grants EXECUTE to PUBLIC on every new function and Supabase adds
-- its own grant to anon (see 0015 and 0033), so every SECURITY DEFINER
-- function below was callable through /rest/v1/rpc by anyone holding the
-- anon key.
--
-- 1. Internal helpers that take a user id and trust it. Anyone could read
--    any learner's completed resources (consumed_resource_ids) or rewrite
--    their skills and XP (evaluate_skills, recompute_xp). The app never calls
--    them directly; their only callers are SECURITY DEFINER functions and
--    triggers, which run as the owner and keep working. sync_topic_progress
--    is scoped to auth.uid() but is likewise internal-only.
revoke execute on function public.consumed_resource_ids(uuid) from public, anon, authenticated;
revoke execute on function public.evaluate_skills(uuid) from public, anon, authenticated;
revoke execute on function public.recompute_xp(uuid) from public, anon, authenticated;
revoke execute on function public.sync_topic_progress(text) from public, anon, authenticated;

-- 2. Trigger functions. Triggers fire whatever the caller's EXECUTE rights,
--    so nobody needs to hold them.
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.guard_profile_privileged_columns() from public, anon, authenticated;
revoke execute on function public.trg_user_progress_recompute_xp() from public, anon, authenticated;
revoke execute on function public.trg_user_resource_recompute_xp() from public, anon, authenticated;
revoke execute on function public.trg_user_project_recompute_xp() from public, anon, authenticated;

-- 3. Functions for signed-in learners and admins. Each already refuses a
--    caller with no auth.uid() or without admin rights; this takes them off
--    the anonymous surface as well, matching 0033's project functions.
do $$
declare f text;
begin
  foreach f in array array[
    'public.ack_skills(text[])',
    'public.complete_resource(text)',
    'public.credit_cross_course_progress(text)',
    'public.enroll_cohort(text)',
    'public.enroll_track(text, text)',
    'public.get_admin_content_counts()',
    'public.get_admin_roster()',
    'public.get_admin_track_stats()',
    'public.get_leaderboard()',
    'public.get_skill_progress()',
    'public.leave_cohort(text)',
    'public.set_resource_progress(text, integer, integer, boolean)',
    'public.set_topic_status(text, text)',
    'public.touch_streak()',
    'public.unenroll_track(text)',
    'public.update_username(text)'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
end $$;

-- Left open to anon on purpose: search_catalog and get_trending_tracks (public
-- catalog data and aggregate counts), is_admin (row-level security policies
-- call it as the querying role), and xp_level (pure arithmetic).

-- 4. Pin xp_level's search_path (linter: function_search_path_mutable).
alter function public.xp_level(integer) set search_path = '';
