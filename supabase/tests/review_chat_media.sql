begin;
insert into auth.users(id,aud,role,created_at,updated_at) values
 ('92000000-0000-4000-8000-000000000001','authenticated','authenticated',now(),now()),
 ('92000000-0000-4000-8000-000000000002','authenticated','authenticated',now(),now());
insert into public.profiles(id,full_name) values ('92000000-0000-4000-8000-000000000001','Photo Sender'),('92000000-0000-4000-8000-000000000002','Photo Other');
create function pg_temp.assert_media(v boolean,m text) returns void language plpgsql as $$begin if not coalesce(v,false) then raise exception '%',m; end if; end$$;
select set_config('request.jwt.claim.sub','92000000-0000-4000-8000-000000000001',true);
set local role authenticated;
insert into storage.objects(bucket_id,name) values ('chat-media','92000000-0000-4000-8000-000000000001/photo.png');
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=1,'sender reads own upload before message');
select public.open_direct_conversation('20000000-0000-4000-8000-000000000001');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=0,'coach cannot read before message');
insert into public.messages(conversation_id,sender_id,body,image_url)
select id,auth.uid(),'forged reference','storage://chat-media/92000000-0000-4000-8000-000000000001/photo.png' from public.conversations where student_id='92000000-0000-4000-8000-000000000001';
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=0,'forged reference cannot authorize');
reset role;
select set_config('request.jwt.claim.sub','92000000-0000-4000-8000-000000000001',true);
set local role authenticated;
insert into public.messages(conversation_id,sender_id,body,image_url)
select id,auth.uid(),'','storage://chat-media/92000000-0000-4000-8000-000000000001/photo.png' from public.conversations where student_id=auth.uid();
select pg_temp.assert_media((select count(*) from public.my_account_storage_objects() where bucket_id='chat-media')=1,'account deletion enumerates image');
reset role;
select set_config('request.jwt.claim.sub','92000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=0,'nonparticipant cannot read');
do $$ begin
 begin
  insert into storage.objects(bucket_id,name) values ('chat-media','92000000-0000-4000-8000-000000000001/forged.png');
  raise exception 'forged chat owner upload allowed';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('storage.allow_delete_query','true',true);
with deleted as (delete from storage.objects where bucket_id='chat-media' and name='92000000-0000-4000-8000-000000000001/photo.png' returning 1)
select pg_temp.assert_media(count(*)=0,'nonparticipant cannot delete image') from deleted;
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=1,'recipient reads referenced sender image');
insert into public.blocked_users(blocker_id,blocked_id) values(auth.uid(),'92000000-0000-4000-8000-000000000001');
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=0,'block hides recipient image');
delete from public.blocked_users where blocker_id=auth.uid() and blocked_id='92000000-0000-4000-8000-000000000001';
reset role;
select set_config('request.jwt.claim.sub','92000000-0000-4000-8000-000000000001',true);
set local role authenticated;
insert into public.blocked_users(blocker_id,blocked_id) values(auth.uid(),'10000000-0000-4000-8000-000000000002');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=0,'reverse block hides recipient image');
reset role;
select set_config('request.jwt.claim.sub','92000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=1,'owner retains image access when blocked');
-- Simulate the Storage service setting; the metadata DELETE still uses caller RLS.
select set_config('storage.allow_delete_query','true',true);
delete from storage.objects where bucket_id='chat-media' and name='92000000-0000-4000-8000-000000000001/photo.png';
select pg_temp.assert_media((select count(*) from storage.objects where bucket_id='chat-media')=0,'owner may delete');
reset role;
rollback;
