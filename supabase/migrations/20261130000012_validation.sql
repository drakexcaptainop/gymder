create function private.enforce_gallery_limit() returns trigger language plpgsql security definer set search_path='' as $$
begin
 perform 1 from public.coaches where id=new.coach_id for update;
 if (select count(*) from public.coach_media where coach_id=new.coach_id and id<>new.id)>=6 then
  raise exception using errcode='P0001',message='gallery_limit_reached';
 end if;
 return new;
end $$;
revoke execute on function private.enforce_gallery_limit() from public,anon,authenticated;
create trigger coach_media_limit before insert or update of coach_id on public.coach_media for each row execute function private.enforce_gallery_limit();

create function private.validate_report_target() returns trigger language plpgsql security definer set search_path='' as $$
declare valid boolean:=false;
begin
 case new.target_type
 when 'coach_profile' then
  select private.is_listed_coach(new.target_id) and not private.owns_coach(new.target_id) into valid;
 when 'student_profile' then
  select new.target_id<>auth.uid() and private.can_read_student(new.target_id) into valid;
 when 'ad' then
  select exists(select 1 from public.ads where id=new.target_id and status='active' and (starts_at is null or starts_at<=now()) and (ends_at is null or ends_at>now())) into valid;
 when 'message' then
  select exists(select 1 from public.messages m where m.id=new.target_id and private.is_participant(m.conversation_id)) into valid;
 when 'conversation' then
  select private.is_participant(new.target_id) into valid;
 else valid:=false;
 end case;
 if not coalesce(valid,false) then raise exception using errcode='22023',message='invalid_report_target'; end if;
 return new;
end $$;
revoke execute on function private.validate_report_target() from public,anon,authenticated;
create trigger moderation_validate_target before insert on public.moderation_reports for each row execute function private.validate_report_target();
