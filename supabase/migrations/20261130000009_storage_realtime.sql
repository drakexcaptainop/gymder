-- Catalog media is public; verification documents and chat attachments remain private.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('avatars','avatars',true,10485760,array['image/jpeg','image/png','image/webp','image/gif','image/heic','image/heif']),
 ('coach-gallery','coach-gallery',true,52428800,array['image/jpeg','image/png','image/webp','image/gif','image/heic','image/heif','video/mp4','video/quicktime','video/webm','video/3gpp']),
 ('verification-docs','verification-docs',false,20971520,array['application/pdf','image/jpeg','image/png','image/webp','image/heic','image/heif']),
 ('chat-media','chat-media',false,10485760,array['image/jpeg','image/png','image/webp','image/gif','image/heic','image/heif'])
on conflict(id) do update set public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
create function private.can_read_profile_media(p_owner text) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.profiles p where p.id::text=p_owner and
  (p.id=auth.uid() or (private.can_see_profile(p.id) and not private.blocked_between(auth.uid(),p.id))));
$$;
create function private.can_read_chat_media(p_name text) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and (
   split_part(p_name,'/',1)=auth.uid()::text or exists (
     select 1 from public.messages m where m.sender_id::text=split_part(p_name,'/',1)
       and m.image_url='storage://chat-media/' || p_name and private.is_participant(m.conversation_id)
   ));
$$;
revoke execute on function private.can_read_profile_media(text),private.can_read_chat_media(text) from public,anon,authenticated;
grant execute on function private.can_read_profile_media(text) to anon,authenticated;
grant execute on function private.can_read_chat_media(text) to authenticated;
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
 (bucket_id='chat-media' and private.can_read_chat_media(name));
create policy gymder_chat_insert on storage.objects for insert to authenticated with check
 (bucket_id='chat-media' and split_part(name,'/',1)=auth.uid()::text);
create policy gymder_chat_update on storage.objects for update to authenticated using
 (bucket_id='chat-media' and split_part(name,'/',1)=auth.uid()::text) with check
 (bucket_id='chat-media' and split_part(name,'/',1)=auth.uid()::text);
create policy gymder_chat_delete on storage.objects for delete to authenticated using
 (bucket_id='chat-media' and split_part(name,'/',1)=auth.uid()::text);
alter publication supabase_realtime add table public.messages;
-- Edge deletion enumerates only objects belonging to the verified caller.
create function public.my_account_storage_objects() returns table(bucket_id text, name text)
language sql stable security definer set search_path='' as $$
 select o.bucket_id,o.name from storage.objects o where auth.uid() is not null
 and ((o.bucket_id in ('avatars','coach-gallery','verification-docs') and split_part(o.name,'/',1)=auth.uid()::text)
   or (o.bucket_id='chat-media' and split_part(o.name,'/',1)=auth.uid()::text))
 order by o.bucket_id,o.name;
$$;
revoke execute on function public.my_account_storage_objects() from public,anon,authenticated;
grant execute on function public.my_account_storage_objects() to authenticated;
