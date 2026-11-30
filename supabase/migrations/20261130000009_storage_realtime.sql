-- Private buckets are intentional: all downloads go through object RLS.
insert into storage.buckets(id,name,public) values
 ('avatars','avatars',false),('coach-gallery','coach-gallery',false),
 ('verification-docs','verification-docs',false),('chat-media','chat-media',false)
on conflict(id) do update set public=false;
create function private.can_read_profile_media(p_owner text) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.profiles p where p.id::text=p_owner and
  (p.id=auth.uid() or (private.can_see_profile(p.id) and not private.blocked_between(auth.uid(),p.id))));
$$;
create function private.can_use_chat_media(p_conversation text) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.conversations c where c.id::text=p_conversation and private.is_participant(c.id));
$$;
revoke execute on function private.can_read_profile_media(text),private.can_use_chat_media(text) from public,anon,authenticated;
grant execute on function private.can_read_profile_media(text) to anon,authenticated;
grant execute on function private.can_use_chat_media(text) to authenticated;
create policy gymder_profile_media_read on storage.objects for select to anon,authenticated using
 (bucket_id in ('avatars','coach-gallery') and private.can_read_profile_media(split_part(name,'/',1)));
create policy gymder_profile_media_insert on storage.objects for insert to authenticated with check
 (bucket_id in ('avatars','coach-gallery','verification-docs') and split_part(name,'/',1)=auth.uid()::text);
create policy gymder_profile_media_update on storage.objects for update to authenticated using
 (bucket_id in ('avatars','coach-gallery','verification-docs') and split_part(name,'/',1)=auth.uid()::text)
 with check (bucket_id in ('avatars','coach-gallery','verification-docs') and split_part(name,'/',1)=auth.uid()::text);
create policy gymder_profile_media_delete on storage.objects for delete to authenticated using
 (bucket_id in ('avatars','coach-gallery','verification-docs') and split_part(name,'/',1)=auth.uid()::text);
create policy gymder_verification_read on storage.objects for select to authenticated using
 (bucket_id='verification-docs' and split_part(name,'/',1)=auth.uid()::text);
create policy gymder_chat_read on storage.objects for select to authenticated using
 (bucket_id='chat-media' and private.can_use_chat_media(split_part(name,'/',1)));
create policy gymder_chat_insert on storage.objects for insert to authenticated with check
 (bucket_id='chat-media' and private.can_use_chat_media(split_part(name,'/',1)) and split_part(name,'/',2)=auth.uid()::text);
create policy gymder_chat_delete on storage.objects for delete to authenticated using
 (bucket_id='chat-media' and private.can_use_chat_media(split_part(name,'/',1)) and split_part(name,'/',2)=auth.uid()::text);
alter publication supabase_realtime add table public.messages;
-- Edge deletion enumerates only objects belonging to the verified caller.
create function public.my_account_storage_objects() returns table(bucket_id text, name text)
language sql stable security definer set search_path='' as $$
 select o.bucket_id,o.name from storage.objects o where auth.uid() is not null
 and ((o.bucket_id in ('avatars','coach-gallery','verification-docs') and split_part(o.name,'/',1)=auth.uid()::text)
   or (o.bucket_id='chat-media' and split_part(o.name,'/',2)=auth.uid()::text and o.owner_id=auth.uid()::text))
 order by o.bucket_id,o.name;
$$;
revoke execute on function public.my_account_storage_objects() from public,anon,authenticated;
grant execute on function public.my_account_storage_objects() to authenticated;
