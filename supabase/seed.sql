-- Gymder: demo coaches, taken from the Dart mocks. Safe to run more than once.
-- The auth users have no password and use the reserved example.com domain, so
-- nobody can sign in as them. Coaches are unverified: verification needs an admin.

-- Wrapped in one block so `supabase db query --file` can run it.
do $seed$
begin

-- Supabase Auth expects empty strings (not null) in the token columns when a
-- user is inserted with SQL.
insert into auth.users (instance_id, id, aud, role, email, created_at, updated_at,
                        confirmation_token, recovery_token, email_change)
select '00000000-0000-0000-0000-000000000000', v.id::uuid, 'authenticated', 'authenticated', v.email,
       now(), now(), '', '', ''
from (values
  ('10000000-0000-4000-8000-000000000002', 'demo.carlos@example.com'),
  ('10000000-0000-4000-8000-000000000003', 'demo.ana@example.com'),
  ('10000000-0000-4000-8000-000000000104', 'demo.valeria@example.com'),
  ('10000000-0000-4000-8000-000000000105', 'demo.mateo@example.com')
) as v (id, email)
on conflict (id) do nothing;

-- Older local images do not have this column.
if exists (select 1 from information_schema.columns
           where table_schema = 'auth' and table_name = 'users'
             and column_name = 'email_change_token_new') then
  update auth.users set email_change_token_new = ''
  where email like 'demo.%@example.com' and email_change_token_new is null;
end if;

insert into public.profiles (id, full_name, role) values
  ('10000000-0000-4000-8000-000000000002', 'Carlos Mendoza', 'coach'),
  ('10000000-0000-4000-8000-000000000003', 'Ana Rojas',      'coach'),
  ('10000000-0000-4000-8000-000000000104', 'Valeria Ríos',   'coach'),
  ('10000000-0000-4000-8000-000000000105', 'Mateo Salas',    'coach')
on conflict (id) do nothing;

insert into public.coaches (id, profile_id, specialty, bio, city, modality, starting_price,
                            trial_class_available, trial_class_price, currency_code) values
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000002', 'Fuerza e hipertrofia',
   'Entrenador personal con 8 años de experiencia en fuerza y ganancia muscular con técnica limpia y progresión medible.',
   'La Paz', 'in_person', 150, true, 50, 'BOB'),
  ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000003', 'Yoga y movilidad',
   'Instructora de yoga y movilidad. Sesiones en línea para todos los niveles con foco en respiración y postura.',
   'Cochabamba', 'online', 120, true, 40, 'BOB'),
  ('20000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000104', 'Fuerza y rehabilitación',
   'Acompaño a personas que empiezan o vuelven a entrenar a ganar fuerza con técnica limpia y sesiones adaptadas.',
   'Cochabamba', 'in_person', 160, true, 45, 'BOB'),
  ('20000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000105', 'Hipertrofia y fuerza',
   'Programas de hipertrofia con seguimiento semanal de cargas para que entiendas el porqué de cada ejercicio.',
   'Cochabamba', 'in_person', 145, false, null, 'BOB')
on conflict (id) do nothing;

-- Populate the extra catalog fields from the corresponding mock coaches.
update public.coaches c set specialties=v.specialties, experience_years=v.experience, languages=v.languages
from (values
 ('20000000-0000-4000-8000-000000000001'::uuid,array['Fuerza','Hipertrofia','Rehabilitación'],8,array['Español','Inglés']),
 ('20000000-0000-4000-8000-000000000002'::uuid,array['Yoga','Movilidad','Pilates'],6,array['Español','Inglés']),
 ('20000000-0000-4000-8000-000000000004'::uuid,array['Fuerza','Hipertrofia','Rehabilitación'],8,array['Español','Inglés']),
 ('20000000-0000-4000-8000-000000000005'::uuid,array['Hipertrofia','Fuerza'],6,array['Español'])
) as v(id,specialties,experience,languages) where c.id=v.id
  and (c.specialties,c.experience_years,c.languages) is distinct from (v.specialties,v.experience,v.languages);
end
$seed$;
