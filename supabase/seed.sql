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

update public.coaches c set zone=v.zone,schedule=v.schedule,gender=v.gender,open_messages=v.open_messages,visible=true,is_paused=false
from (values
 ('20000000-0000-4000-8000-000000000001'::uuid,'Sopocachi · Gimnasio Central','Lun a vie 6:00–21:00 · Sáb 8:00–13:00','m',true),
 ('20000000-0000-4000-8000-000000000002'::uuid,'Online','Lun a sáb 7:00–20:00','f',true),
 ('20000000-0000-4000-8000-000000000004'::uuid,'Cala Cala · Gimnasio Norte','Lun a vie 6:30–20:30','f',true),
 ('20000000-0000-4000-8000-000000000005'::uuid,'Box Cala Cala','Lun a sáb 7:00–21:00','m',false)
) v(id,zone,schedule,gender,open_messages) where c.id=v.id
 and (c.zone,c.schedule,c.gender,c.open_messages,c.visible,c.is_paused) is distinct from (v.zone,v.schedule,v.gender,v.open_messages,true,false);
insert into public.coach_media(id,coach_id,image_url,sort_order) select v.id::uuid,v.coach_id::uuid,v.image_url,v.sort_order from (values
 ('30000000-0000-4000-8001-000000000001','20000000-0000-4000-8000-000000000001','https://images.unsplash.com/photo-1567013127542-490d757e51fc?w=800',0),
 ('30000000-0000-4000-8001-000000000002','20000000-0000-4000-8000-000000000001','https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=800',1),
 ('30000000-0000-4000-8001-000000000003','20000000-0000-4000-8000-000000000001','https://images.unsplash.com/photo-1517836357463-d25dfeac3438?w=800',2),
 ('30000000-0000-4000-8002-000000000001','20000000-0000-4000-8000-000000000002','https://images.unsplash.com/photo-1518611012118-696072aa579a?w=800',0),
 ('30000000-0000-4000-8002-000000000002','20000000-0000-4000-8000-000000000002','https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=800',1),
 ('30000000-0000-4000-8002-000000000003','20000000-0000-4000-8000-000000000002','https://images.unsplash.com/photo-1506126613408-eca07ce68773?w=800',2),
 ('30000000-0000-4000-8004-000000000001','20000000-0000-4000-8000-000000000004','https://images.unsplash.com/photo-1550345332-09e3ac987658?w=800',0),
 ('30000000-0000-4000-8004-000000000002','20000000-0000-4000-8000-000000000004','https://images.unsplash.com/photo-1518310383802-640c2de311b2?w=800',1),
 ('30000000-0000-4000-8004-000000000003','20000000-0000-4000-8000-000000000004','https://images.unsplash.com/photo-1571019614242-c5c5dee9f50b?w=800',2),
 ('30000000-0000-4000-8005-000000000001','20000000-0000-4000-8000-000000000005','https://images.unsplash.com/photo-1583454110551-21f2fa2afe61?w=800',0),
 ('30000000-0000-4000-8005-000000000002','20000000-0000-4000-8000-000000000005','https://images.unsplash.com/photo-1581009146145-b5ef050c2e1e?w=800',1),
 ('30000000-0000-4000-8005-000000000003','20000000-0000-4000-8000-000000000005','https://images.unsplash.com/photo-1526506118085-60ce8714f8c5?w=800',2)
) as v(id,coach_id,image_url,sort_order)
where not exists(select 1 from public.coach_media existing where existing.id=v.id::uuid)
on conflict(id) do nothing;
insert into public.coach_certifications(id,coach_id,name,institution,year) values
 ('40000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','Entrenador Personal Certificado','Instituto del Deporte',2018),
 ('40000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','Profesora de Yoga 500h','Alianza Yoga Andina',2020),
 ('40000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000004','Entrenadora de Fuerza NSCA','Instituto del Deporte',2019),
 ('40000000-0000-4000-8000-000000000005','20000000-0000-4000-8000-000000000005','Especialista en Hipertrofia','Academia Fitness Sur',2020)
on conflict(id) do nothing;
insert into public.plans(id,coach_id,tier,title,price,currency_code,is_popular) select v.id::uuid,v.coach_id::uuid,v.tier::public.plan_tier,v.title,v.price::numeric,v.currency_code,v.is_popular from (values
 ('50000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','start','Plan fuerza',150,'BOB',true),
 ('50000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','start','Plan yoga',120,'BOB',true),
 ('50000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000004','start','Plan fuerza',160,'BOB',true),
 ('50000000-0000-4000-8000-000000000005','20000000-0000-4000-8000-000000000005','start','Plan hipertrofia',145,'BOB',true)
) as v(id,coach_id,tier,title,price,currency_code,is_popular)
where not exists(select 1 from public.plans existing where existing.id=v.id::uuid)
on conflict(id) do nothing;
insert into public.ads(id,advertiser_name,title,destination_url,status,is_house_ad) values
 ('60000000-0000-4000-8000-000000000001','Gymder','Descubre tu entrenamiento','https://example.invalid/gymder','active',true)
on conflict(id) do nothing;
end
$seed$;
