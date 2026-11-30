begin;
insert into auth.users(id,aud,role,created_at,updated_at) values
 ('93000000-0000-4000-8000-000000000001','authenticated','authenticated',now(),now()),
 ('93000000-0000-4000-8000-000000000002','authenticated','authenticated',now(),now());
insert into public.profiles(id,full_name,role) values ('93000000-0000-4000-8000-000000000001','Deleted Coach','coach'),('93000000-0000-4000-8000-000000000002','Student','student');
insert into public.coaches(id,profile_id,is_verified,verified_at,verified_by) values ('94000000-0000-4000-8000-000000000001','93000000-0000-4000-8000-000000000001',true,now(),'93000000-0000-4000-8000-000000000001');
insert into public.plans(coach_id,tier,title,price,currency_code) values ('94000000-0000-4000-8000-000000000001','start','Plan',10,'BOB');
insert into public.contact_requests(id,student_id,coach_id) values ('95000000-0000-4000-8000-000000000001','93000000-0000-4000-8000-000000000002','94000000-0000-4000-8000-000000000001');
update public.contact_requests set status='accepted' where id='95000000-0000-4000-8000-000000000001';
insert into public.reviews(student_id,coach_id,rating) values ('93000000-0000-4000-8000-000000000002','94000000-0000-4000-8000-000000000001',5);
insert into public.messages(conversation_id,sender_id,body,image_url) select id,'93000000-0000-4000-8000-000000000001','','storage://chat-media/93000000-0000-4000-8000-000000000001/photo.png' from public.conversations where coach_id='94000000-0000-4000-8000-000000000001';
insert into public.swipes(student_id,coach_id,type,session_id) values ('93000000-0000-4000-8000-000000000002','94000000-0000-4000-8000-000000000001','pass','cascade');
insert into public.coach_verifications(coach_id,id_document_path,certification_document_path) values ('94000000-0000-4000-8000-000000000001','id','cert');
insert into public.blocked_users(blocker_id,blocked_id) values ('93000000-0000-4000-8000-000000000001','93000000-0000-4000-8000-000000000002');
do $$begin
 if not exists(select 1 from public.notifications where recipient_id='93000000-0000-4000-8000-000000000001') then raise exception 'fixture missing notification'; end if;
end$$;
delete from auth.users where id='93000000-0000-4000-8000-000000000001';
do $$begin
 if exists(select 1 from public.profiles where id='93000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.coaches where id='94000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.plans where coach_id='94000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.contact_requests where coach_id='94000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.conversations where coach_id='94000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.messages where sender_id='93000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.reviews where coach_id='94000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.swipes where coach_id='94000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.notifications where recipient_id='93000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.blocked_users where blocker_id='93000000-0000-4000-8000-000000000001')
 or exists(select 1 from public.coach_verifications where coach_id='94000000-0000-4000-8000-000000000001') then raise exception 'account cascade left records'; end if;
end$$;
rollback;
