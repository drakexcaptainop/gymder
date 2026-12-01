begin;
\ir _assertions.sql
select pg_temp.get(:'student','chat/openDirectConversation',pg_temp.pair_args(:'student',:'coach'))->>'id' as chat \gset
select format('storage://chat-media/chat/%s/imagen.png',:'student'::uuid) as reference \gset
select pg_temp.check_value(pg_temp.get(:'student','media/readAuth',jsonb_build_object(
  'owner',:'student'::uuid,'reference',:'reference'))='true','dueño puede leer antes de enviar');
select pg_temp.check_value(pg_temp.get(:'owner','media/readAuth',jsonb_build_object(
  'owner',:'student'::uuid,'reference',:'reference'))='false','solo el dueño antes de enviar');
select pg_temp.err(:'owner','chat/sendMessage',jsonb_build_object(
  'sender_id',:'owner'::uuid,'conversation_id',:'chat','image_url',:'reference'),'invalid_document_path');
select pg_temp.get(:'student','chat/sendMessage',jsonb_build_object(
  'sender_id',:'student'::uuid,'conversation_id',:'chat','image_url',:'reference','text',''));
select pg_temp.check_value(pg_temp.get(:'owner','media/readAuth',jsonb_build_object(
  'owner',:'student'::uuid,'reference',:'reference'))='true','destinatario lee el objeto referenciado');
select pg_temp.check_value(pg_temp.get(:'alternate','media/readAuth',jsonb_build_object(
  'owner',:'student'::uuid,'reference',:'reference'))='false','tercero no puede leer');
select pg_temp.check_value(pg_temp.get(:'owner','chat/getConversationSummaries',jsonb_build_object('profile_id',:'owner'::uuid))
  ->0->>'unread_count'='1','resumen incluye no leídos');
select pg_temp.check_value(pg_temp.get(:'owner','chat/markMessagesAsRead',jsonb_build_object(
  'conversation_id',:'chat','reader_id',:'owner'::uuid))='1','marca el mensaje una vez');
select pg_temp.check_value(pg_temp.get(:'owner','chat/markMessagesAsRead',jsonb_build_object(
  'conversation_id',:'chat','reader_id',:'owner'::uuid))='0','marcar leído es idempotente');
select pg_temp.get(:'owner','moderation/blockUser',jsonb_build_object('blocker_id',:'owner'::uuid,'blocked_user_id',:'student'::uuid));
select pg_temp.check_value(pg_temp.get(:'owner','media/readAuth',jsonb_build_object(
  'owner',:'student'::uuid,'reference',:'reference'))='false','bloqueo saliente retira acceso al destinatario');
select pg_temp.get(:'owner','moderation/unblockUser',jsonb_build_object('blocker_id',:'owner'::uuid,'blocked_user_id',:'student'::uuid));
select pg_temp.get(:'student','moderation/blockUser',jsonb_build_object('blocker_id',:'student'::uuid,'blocked_user_id',:'owner'::uuid));
select pg_temp.check_value(pg_temp.get(:'owner','media/readAuth',jsonb_build_object(
  'owner',:'student'::uuid,'reference',:'reference'))='false','bloqueo entrante retira acceso al destinatario');
select pg_temp.check_value(pg_temp.get(:'student','media/readAuth',jsonb_build_object(
  'owner',:'student'::uuid,'reference',:'reference'))='true','dueño conserva su archivo');
select pg_temp.err(:'student','media/presignAuth',jsonb_build_object('owner',:'coach'::uuid),'coach_not_owned');
select pg_temp.err(:'owner','coach-profile/submitVerification',pg_temp.coach_args(:'coach')||
  jsonb_build_object('id_document_url','verification/'||:'student'::uuid||'/doc.pdf',
    'certification_document_url','verification/'||:'owner'::uuid||'/cert.pdf'),'invalid_document_path');
select pg_temp.get(:'owner','coach-profile/submitVerification',pg_temp.coach_args(:'coach')||
  jsonb_build_object('id_document_url','verification/'||:'owner'::uuid||'/doc.pdf',
    'certification_document_url','verification/'||:'owner'::uuid||'/cert.pdf'));
select pg_temp.check_value((select status='in_review' from public.coach_verifications where coach_id=:'coach'),'verificación en revisión');
rollback;
