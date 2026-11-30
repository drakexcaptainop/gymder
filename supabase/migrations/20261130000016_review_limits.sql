-- One UTC-day budget shared by direct requests and swipe RPCs. Usage is
-- independent of mutable/deletable requests and removed only by swipe undo.
create table private.super_interest_usage (
 student_id uuid not null references public.profiles(id) on delete cascade,
 usage_day date not null default ((now() at time zone 'UTC')::date),
 request_id uuid, swipe_id uuid,
 primary key(student_id,usage_day)
);
revoke all on private.super_interest_usage from public,anon,authenticated;
create function private.reserve_super_interest() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='contact_requests' then
  if not new.is_super_interest then return new; end if;
  if tg_op='UPDATE' and old.is_super_interest then return new; end if;
  perform 1 from public.profiles where id=new.student_id for update;
  begin
   insert into private.super_interest_usage(student_id,request_id) values(new.student_id,new.id);
  exception when unique_violation then raise exception using errcode='P0001',message='super_interest_limit'; end;
 else
  if new.type <> 'super_interest' then return new; end if;
  perform 1 from public.profiles where id=new.student_id for update;
  if new.created_contact_request_id is not null then
   update private.super_interest_usage set swipe_id=new.id
    where student_id=new.student_id and usage_day=(now() at time zone 'UTC')::date
      and request_id=new.created_contact_request_id and swipe_id is null;
   if found then return new; end if;
  end if;
  begin
   insert into private.super_interest_usage(student_id,swipe_id) values(new.student_id,new.id);
  exception when unique_violation then raise exception using errcode='P0001',message='super_interest_limit'; end;
 end if;
 return new;
end $$;
revoke execute on function private.reserve_super_interest() from public,anon,authenticated;
create trigger request_super_interest_limit before insert or update of is_super_interest on public.contact_requests
 for each row execute function private.reserve_super_interest();
create trigger swipe_super_interest_limit before insert on public.swipes
 for each row execute function private.reserve_super_interest();
revoke insert,update,delete,truncate on public.coach_stats from public,anon,authenticated;
