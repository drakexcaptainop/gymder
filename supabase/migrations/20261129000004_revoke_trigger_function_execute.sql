-- Postgres lets everyone execute a new function by default. These "security definer"
-- functions are only meant to run as triggers, so remove that permission.
-- Triggers keep firing: execute permission is not checked when a trigger runs.
revoke execute on function
  public.check_contact_request_participants(),
  public.check_favorite_is_student(),
  public.check_message_sender(),
  public.check_review_has_conversation(),
  public.notify_contact_request_created(),
  public.notify_contact_request_resolved(),
  public.notify_review_created(),
  public.open_conversation_on_accept()
from public, anon, authenticated;
