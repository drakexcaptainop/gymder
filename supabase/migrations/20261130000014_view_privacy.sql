create policy profile_view_block_privacy on public.coach_profile_views as restrictive for select to authenticated
 using(viewer_id is null or private.pair_unblocked(viewer_id,coach_id));
