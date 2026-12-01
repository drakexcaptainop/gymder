-- PostgREST UPSERT includes conflict keys in its UPDATE list. RLS still pins
-- every user_id to auth.uid() in both USING and WITH CHECK.
grant update(user_id) on public.student_profiles,public.user_consents to authenticated;
grant update(user_id,token) on public.device_push_tokens to authenticated;
