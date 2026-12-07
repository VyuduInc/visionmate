-- Visionmate demo seed — run AFTER schema.sql (same SQL editor works).
-- Creates 8 sign-inable demo accounts so a real user can test the whole loop:
--   you subscribe Interest to Maya -> sign in as maya@visionmate.demo -> she
--   sees you in her Interest column -> accepts -> real chat between two accounts.
-- Password for every demo account: demo1234
-- Idempotent: re-running skips existing rows.

create extension if not exists pgcrypto;

-- ---------- demo auth users ----------
-- (auth.users insert requires the full Supabase column set)
with u(id, email) as (values
  ('11111111-1111-4111-8111-111111111111'::uuid,'maya@visionmate.demo'),
  ('22222222-2222-4222-8222-222222222222'::uuid,'daniel@visionmate.demo'),
  ('33333333-3333-4333-8333-333333333333'::uuid,'priya@visionmate.demo'),
  ('44444444-4444-4444-8444-444444444444'::uuid,'marcus@visionmate.demo'),
  ('55555555-5555-4555-8555-555555555555'::uuid,'elena@visionmate.demo'),
  ('66666666-6666-4666-8666-666666666666'::uuid,'jasmine@visionmate.demo'),
  ('77777777-7777-4777-8777-777777777777'::uuid,'theo@visionmate.demo'),
  ('88888888-8888-4888-8888-888888888888'::uuid,'aisha@visionmate.demo'))
insert into auth.users
  (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
   raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
select '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated',
       u.email, crypt('demo1234', gen_salt('bf')), now(),
       '{"provider":"email","providers":["email"]}', '{}', now(), now()
from u
on conflict (id) do nothing;

with u(id, email) as (values
  ('11111111-1111-4111-8111-111111111111'::uuid,'maya@visionmate.demo'),
  ('22222222-2222-4222-8222-222222222222'::uuid,'daniel@visionmate.demo'),
  ('33333333-3333-4333-8333-333333333333'::uuid,'priya@visionmate.demo'),
  ('44444444-4444-4444-8444-444444444444'::uuid,'marcus@visionmate.demo'),
  ('55555555-5555-4555-8555-555555555555'::uuid,'elena@visionmate.demo'),
  ('66666666-6666-4666-8666-666666666666'::uuid,'jasmine@visionmate.demo'),
  ('77777777-7777-4777-8777-777777777777'::uuid,'theo@visionmate.demo'),
  ('88888888-8888-4888-8888-888888888888'::uuid,'aisha@visionmate.demo'))
insert into auth.identities
  (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), u.id::text, u.id,
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
       'email', now(), now(), now()
from u
on conflict do nothing;

-- ---------- profiles ----------
insert into public.profiles
  (id, name, age, city, gender, seeking, headline, bio,
   money_badge, money_details, money_note, goals_badge, goals_note,
   show_money, show_goals, prompts)
values
 ('11111111-1111-4111-8111-111111111111','Maya',29,'Atlanta, GA','Woman','men',
  'Pediatric nurse becoming a nurse practitioner. Dreaming of a farmhouse with a porch swing.',
  'Night-shift survivor, gospel brunch regular, and the friend who remembers your birthday. I want a home that is loud with people and quiet with land.',
  'flow','{"talk"}','','together','I want someone to build the farm with, not show it to.',
  true,true,'[["My love language","Cooking for you after a twelve hour shift."],["Non-negotiable","Sunday dinners with my mama."]]'),
 ('22222222-2222-4222-8222-222222222222','Daniel',33,'Denver, CO','Man','women',
  'Architect building a timber-frame cabin by hand, one weekend at a time.',
  'Mountains, maps, and drawing things before they exist. I want a partner who likes muddy boots and quiet mornings.',
  'even','{"splitdates"}','','before','',
  true,true,'[["Weekend plans","Raising rafters with my brother."]]'),
 ('33333333-3333-4333-8333-333333333333','Priya',31,'Seattle, WA','Woman','men',
  'Engineering lead planning a sabbatical year sailing the Pacific Northwest.',
  'I debug systems at work and sail on weekends. Looking for someone who thinks a rainy day is a good excuse to read.',
  'income','{"talk"}','','both','',
  true,true,'[["I geek out on","Weather models and tide charts."]]'),
 ('44444444-4444-4444-8444-444444444444','Marcus',35,'Chicago, IL','Man','women',
  'High school coach saving to open a youth sports center on the South Side.',
  'Coach, uncle, grill master. I believe every kid deserves a gym that is open late.',
  'provider','{"payfirst","saving"}','','together','',
  true,true,'[["Proudest moment","Seeing my first team graduate."]]'),
 ('55555555-5555-4555-8555-555555555555','Elena',27,'Brooklyn, NY','Woman','men',
  'Illustrator working on her first picture book. Wants a sunlit studio loft.',
  'I draw small animals with big feelings. Coffee shop regular. I would love a partner who reads my drafts and tells me the truth.',
  'split','{"splitdates"}','','before','',
  true,true,'[["Currently reading","Everything by Tove Jansson."]]'),
 ('66666666-6666-4666-8666-666666666666','Jasmine',34,'Charlotte, NC','Woman','men',
  'Opening a neighborhood bakery with an apartment upstairs.',
  'Up at 4 a.m. for sourdough, in bed by 9. Looking for someone who appreciates a good crumb and an early night.',
  'even','{}','','together','',
  true,true,'[["Signature bake","Brown butter cardamom buns."]]'),
 ('77777777-7777-4777-8777-777777777777','Theo',32,'Portland, OR','Man','women',
  'Physical therapist who wants a big garden and a dog named Seneca.',
  'Helping people walk again is the best job I know. At home I am mostly outside.',
  'flow','{}','','both','',
  true,true,'[["Green flag","You text back about plants."]]'),
 ('88888888-8888-4888-8888-888888888888','Aisha',28,'Houston, TX','Woman','men',
  'Law student on her way to becoming an immigration attorney.',
  'Daughter of immigrants, fluent in three languages and in my mom''s cooking. I want a partner who is as driven as they are kind.',
  'split','{"separate","talk"}','','before','',
  true,true,'[["Life goal","Open a legal aid office in my hometown."]]')
on conflict (id) do nothing;

-- "for better or for worse" clauses
update public.profiles set clauses='{"dating":"talk","engaged":"sessions","marriage":"ladder","fidelity":"zero","note":"My grandparents were married 54 years. Quitting is not the family business."}' where id='11111111-1111-4111-8111-111111111111';
update public.profiles set clauses='{"dating":"talk","engaged":"sessions","marriage":"sessions","fidelity":"repair"}' where id='22222222-2222-4222-8222-222222222222';
update public.profiles set clauses='{"dating":"talk","engaged":"talk","marriage":"sessions","fidelity":"casebycase"}' where id='33333333-3333-4333-8333-333333333333';
update public.profiles set clauses='{"dating":"sessions","engaged":"ladder","marriage":"ladder","fidelity":"zero","note":"Coaching taught me the comeback is a skill. So is staying."}' where id='44444444-4444-4444-8444-444444444444';
update public.profiles set clauses='{"engaged":"sessions","marriage":"ladder","fidelity":"repair"}' where id='88888888-8888-4888-8888-888888888888';

-- "what I bring" + non-negotiables
update public.profiles set bring='["cook","family","care"]', nonneg='{"items":["kids","faith","smoke"],"note":"Faith and family dinner are not negotiable."}' where id='11111111-1111-4111-8111-111111111111';
update public.profiles set bring='["build","handy","steady"]', nonneg='{"items":["pets","kids"]}' where id='22222222-2222-4222-8222-222222222222';
update public.profiles set bring='["steady","handy","garden"]', nonneg='{"items":["sober"]}' where id='33333333-3333-4333-8333-333333333333';
update public.profiles set bring='["home","cook","family"]', nonneg='{"items":["kids","fam"]}' where id='44444444-4444-4444-8444-444444444444';
update public.profiles set bring='["garden","cook"]', nonneg='{"items":["pets","city"]}' where id='55555555-5555-4555-8555-555555555555';
update public.profiles set bring='["cook","care","steady"]', nonneg='{"items":["smoke"]}' where id='66666666-6666-4666-8666-666666666666';
update public.profiles set bring='["garden","care","home"]', nonneg='{"items":["pets","kids"]}' where id='77777777-7777-4777-8777-777777777777';
update public.profiles set bring='["family","cook","care"]', nonneg='{"items":["faith","kids","fam"]}' where id='88888888-8888-4888-8888-888888888888';

-- ---------- photos (art-descriptor placeholders until real uploads exist) ----------
insert into public.photos (owner_id, kind, storage_path, caption, meta, status, position) values
 -- maya
 ('11111111-1111-4111-8111-111111111111','headshot','art:{"s":"portrait","skin":"#8D5A3B","hair":"#1E1414","hs":"curly","shirt":"#E0B341","bg":"#FCE3D6"}','','{"s":"portrait","skin":"#8D5A3B","hair":"#1E1414","hs":"curly","shirt":"#E0B341","bg":"#FCE3D6"}','approved',0),
 ('11111111-1111-4111-8111-111111111111','headshot','art:{"s":"portrait","skin":"#8D5A3B","hair":"#1E1414","hs":"curly","shirt":"#E0B341","park":true}','','{"s":"portrait","skin":"#8D5A3B","hair":"#1E1414","hs":"curly","shirt":"#E0B341","park":true}','approved',1),
 ('11111111-1111-4111-8111-111111111111','living','art:{"s":"living","sofa":"#C9776B","rug":"#E0B341"}','My apartment living room','{"s":"living","sofa":"#C9776B","rug":"#E0B341"}','approved',0),
 ('11111111-1111-4111-8111-111111111111','living','art:{"s":"kitchen","c":"#C9776B"}','Tiny kitchen, big meals','{"s":"kitchen","c":"#C9776B"}','approved',1),
 -- daniel
 ('22222222-2222-4222-8222-222222222222','headshot','art:{"s":"portrait","skin":"#E4B796","hair":"#8A5A2E","hs":"short","shirt":"#3E6B4F","beard":true,"bg":"#DCE9E0"}','','{"s":"portrait","skin":"#E4B796","hair":"#8A5A2E","hs":"short","shirt":"#3E6B4F","beard":true,"bg":"#DCE9E0"}','approved',0),
 ('22222222-2222-4222-8222-222222222222','headshot','art:{"s":"portrait","skin":"#E4B796","hair":"#8A5A2E","hs":"short","shirt":"#3E6B4F","beard":true,"park":true}','','{"s":"portrait","skin":"#E4B796","hair":"#8A5A2E","hs":"short","shirt":"#3E6B4F","beard":true,"park":true}','approved',1),
 ('22222222-2222-4222-8222-222222222222','living','art:{"s":"loft"}','Downtown loft','{"s":"loft"}','approved',0),
 ('22222222-2222-4222-8222-222222222222','living','art:{"s":"office"}','Drafting corner','{"s":"office"}','approved',1),
 -- priya
 ('33333333-3333-4333-8333-333333333333','headshot','art:{"s":"portrait","skin":"#B9825E","hair":"#1A1210","hs":"long","shirt":"#2F7D8A","bg":"#E2EEF5"}','','{"s":"portrait","skin":"#B9825E","hair":"#1A1210","hs":"long","shirt":"#2F7D8A","bg":"#E2EEF5"}','approved',0),
 ('33333333-3333-4333-8333-333333333333','headshot','art:{"s":"portrait","skin":"#B9825E","hair":"#1A1210","hs":"long","shirt":"#2F7D8A","park":true}','','{"s":"portrait","skin":"#B9825E","hair":"#1A1210","hs":"long","shirt":"#2F7D8A","park":true}','approved',1),
 ('33333333-3333-4333-8333-333333333333','living','art:{"s":"living","sofa":"#3E5C76","rug":"#BFE6D6"}','Living room with the good light','{"s":"living","sofa":"#3E5C76","rug":"#BFE6D6"}','approved',0),
 ('33333333-3333-4333-8333-333333333333','living','art:{"s":"books"}','Too many books','{"s":"books"}','approved',1),
 -- marcus
 ('44444444-4444-4444-8444-444444444444','headshot','art:{"s":"portrait","skin":"#5C3A26","hair":"#140E0B","hs":"fade","shirt":"#C9345E","beard":true,"bg":"#F3E1D4"}','','{"s":"portrait","skin":"#5C3A26","hair":"#140E0B","hs":"fade","shirt":"#C9345E","beard":true,"bg":"#F3E1D4"}','approved',0),
 ('44444444-4444-4444-8444-444444444444','headshot','art:{"s":"portrait","skin":"#5C3A26","hair":"#140E0B","hs":"fade","shirt":"#C9345E","beard":true,"park":true}','','{"s":"portrait","skin":"#5C3A26","hair":"#140E0B","hs":"fade","shirt":"#C9345E","beard":true,"park":true}','approved',1),
 ('44444444-4444-4444-8444-444444444444','living','art:{"s":"living","sofa":"#2F2B33","rug":"#C9345E"}','Living room','{"s":"living","sofa":"#2F2B33","rug":"#C9345E"}','approved',0),
 ('44444444-4444-4444-8444-444444444444','living','art:{"s":"court"}','Saturday gym','{"s":"court"}','approved',1),
 -- elena
 ('55555555-5555-4555-8555-555555555555','headshot','art:{"s":"portrait","skin":"#F0C9A8","hair":"#B5562E","hs":"bun","shirt":"#5A4A7A","bg":"#F5E6DA"}','','{"s":"portrait","skin":"#F0C9A8","hair":"#B5562E","hs":"bun","shirt":"#5A4A7A","bg":"#F5E6DA"}','approved',0),
 ('55555555-5555-4555-8555-555555555555','headshot','art:{"s":"portrait","skin":"#F0C9A8","hair":"#B5562E","hs":"bun","shirt":"#5A4A7A","park":true}','','{"s":"portrait","skin":"#F0C9A8","hair":"#B5562E","hs":"bun","shirt":"#5A4A7A","park":true}','approved',1),
 ('55555555-5555-4555-8555-555555555555','living','art:{"s":"studio"}','Corner I draw in','{"s":"studio"}','approved',0),
 ('55555555-5555-4555-8555-555555555555','living','art:{"s":"bedroom","b":"#D98E73"}','Bedroom','{"s":"bedroom","b":"#D98E73"}','approved',1),
 -- jasmine
 ('66666666-6666-4666-8666-666666666666','headshot','art:{"s":"portrait","skin":"#7A4A30","hair":"#2A1A12","hs":"long","shirt":"#D9822B","bg":"#F7E8D8"}','','{"s":"portrait","skin":"#7A4A30","hair":"#2A1A12","hs":"long","shirt":"#D9822B","bg":"#F7E8D8"}','approved',0),
 ('66666666-6666-4666-8666-666666666666','headshot','art:{"s":"portrait","skin":"#7A4A30","hair":"#2A1A12","hs":"long","shirt":"#D9822B","park":true}','','{"s":"portrait","skin":"#7A4A30","hair":"#2A1A12","hs":"long","shirt":"#D9822B","park":true}','approved',1),
 ('66666666-6666-4666-8666-666666666666','living','art:{"s":"kitchen","c":"#D9822B"}','Where the magic happens','{"s":"kitchen","c":"#D9822B"}','approved',0),
 ('66666666-6666-4666-8666-666666666666','living','art:{"s":"living","sofa":"#4F6D7A"}','Living room','{"s":"living","sofa":"#4F6D7A"}','approved',1),
 -- theo
 ('77777777-7777-4777-8777-777777777777','headshot','art:{"s":"portrait","skin":"#E9C2A0","hair":"#C9A060","hs":"short","shirt":"#6E7F5E","bg":"#E7F0DA"}','','{"s":"portrait","skin":"#E9C2A0","hair":"#C9A060","hs":"short","shirt":"#6E7F5E","bg":"#E7F0DA"}','approved',0),
 ('77777777-7777-4777-8777-777777777777','headshot','art:{"s":"portrait","skin":"#E9C2A0","hair":"#C9A060","hs":"short","shirt":"#6E7F5E","park":true}','','{"s":"portrait","skin":"#E9C2A0","hair":"#C9A060","hs":"short","shirt":"#6E7F5E","park":true}','approved',1),
 ('77777777-7777-4777-8777-777777777777','living','art:{"s":"living","sofa":"#8FB3A0"}','Living room','{"s":"living","sofa":"#8FB3A0"}','approved',0),
 ('77777777-7777-4777-8777-777777777777','living','art:{"s":"garden"}','Community garden plot','{"s":"garden"}','approved',1),
 -- aisha
 ('88888888-8888-4888-8888-888888888888','headshot','art:{"s":"portrait","skin":"#A8714E","hair":"#24170F","hs":"long","shirt":"#3D4E7A","bg":"#E6E1F2"}','','{"s":"portrait","skin":"#A8714E","hair":"#24170F","hs":"long","shirt":"#3D4E7A","bg":"#E6E1F2"}','approved',0),
 ('88888888-8888-4888-8888-888888888888','headshot','art:{"s":"portrait","skin":"#A8714E","hair":"#24170F","hs":"long","shirt":"#3D4E7A","park":true}','','{"s":"portrait","skin":"#A8714E","hair":"#24170F","hs":"long","shirt":"#3D4E7A","park":true}','approved',1),
 ('88888888-8888-4888-8888-888888888888','living','art:{"s":"books"}','Study wall','{"s":"books"}','approved',0),
 ('88888888-8888-4888-8888-888888888888','living','art:{"s":"living","sofa":"#7B4FD0","rug":"#E0B341"}','Living room','{"s":"living","sofa":"#7B4FD0","rug":"#E0B341"}','approved',1)
on conflict do nothing;

-- ---------- pins ----------
insert into public.pins (owner_id, category, kind, title, note, meta, aspect, position) values
 -- maya
 ('11111111-1111-4111-8111-111111111111','home','photo','Farmhouse with a red barn','Ten acres outside the city. Chickens are non-negotiable.','{"s":"farmhouse"}',1.2,0),
 ('11111111-1111-4111-8111-111111111111','career','photo','Nurse practitioner, class of 2027','Two more years of school.','{"s":"grad"}',1,1),
 ('11111111-1111-4111-8111-111111111111','career','photo','Free Saturday clinic','For kids in my old neighborhood.','{"s":"clinic"}',.9,2),
 ('11111111-1111-4111-8111-111111111111','dreams','photo','Visit Ghana with my grandmother','She has not been home in thirty years.','{"s":"beach"}',1.3,3),
 ('11111111-1111-4111-8111-111111111111','home','photo','Kitchen garden','Collards, okra, sweet potatoes.','{"s":"garden"}',.8,4),
 ('11111111-1111-4111-8111-111111111111','dreams','note','"Build the table, then invite everyone."','', '{}',1,5),
 -- daniel
 ('22222222-2222-4222-8222-222222222222','home','photo','The cabin, finished','Half done. Roof goes on in spring.','{"s":"cabin"}',1.3,0),
 ('22222222-2222-4222-8222-222222222222','career','photo','Open my own design studio','Small residential projects.','{"s":"office"}',.9,1),
 ('22222222-2222-4222-8222-222222222222','dreams','photo','Climb every 14er in Colorado','31 down, 27 to go.','{"s":"mountains"}',1.1,2),
 ('22222222-2222-4222-8222-222222222222','home','photo','Wood stove and a reading chair','','{"s":"living","sofa":"#8A5A3B"}',.8,3),
 ('22222222-2222-4222-8222-222222222222','dreams','note','"Slow work is still work."','','{}',1,4),
 -- priya
 ('33333333-3333-4333-8333-333333333333','dreams','photo','A year on the water','Leave in 2028, if the boat agrees.','{"s":"sail"}',1.25,0),
 ('33333333-3333-4333-8333-333333333333','home','photo','Houseboat or a loft by the water','','{"s":"loft"}',1,1),
 ('33333333-3333-4333-8333-333333333333','career','photo','Start a climate-tech company','','{"s":"cafe"}',.85,2),
 ('33333333-3333-4333-8333-333333333333','dreams','photo','Write a book about sailing solo','','{"s":"books"}',.9,3),
 ('33333333-3333-4333-8333-333333333333','career','note','"Ship things that outlast me."','','{}',1,4),
 -- marcus
 ('44444444-4444-4444-8444-444444444444','career','photo','The center','Two courts, a study room and a kitchen.','{"s":"court"}',1,0),
 ('44444444-4444-4444-8444-444444444444','home','photo','A house near my sister','','{"s":"house","rf":"#2F2B33"}',1.1,1),
 ('44444444-4444-4444-8444-444444444444','dreams','photo','Coach my own kids someday','','{"s":"family"}',.9,2),
 ('44444444-4444-4444-8444-444444444444','dreams','note','"Every kid deserves a gym that is open late."','','{}',1,3),
 ('44444444-4444-4444-8444-444444444444','career','note','"Fundraise, then build, then open the doors."','','{}',1,4),
 -- elena
 ('55555555-5555-4555-8555-555555555555','home','photo','Studio loft with north light','','{"s":"loft"}',1.2,0),
 ('55555555-5555-4555-8555-555555555555','career','photo','My picture book on shelves','Pitching to publishers in spring.','{"s":"studio"}',1,1),
 ('55555555-5555-4555-8555-555555555555','dreams','photo','Draw my way through Lisbon','','{"s":"city"}',.95,2),
 ('55555555-5555-4555-8555-555555555555','career','photo','Illustrate ten books by 40','','{"s":"books"}',.8,3),
 ('55555555-5555-4555-8555-555555555555','dreams','note','"Small animals, big feelings."','','{}',1,4),
 -- jasmine
 ('66666666-6666-4666-8666-666666666666','career','photo','Rise & Shine Bakery','Signing a lease next year.','{"s":"bakery"}',1.2,0),
 ('66666666-6666-4666-8666-666666666666','home','photo','Apartment above the shop','','{"s":"loft"}',1,1),
 ('66666666-6666-4666-8666-666666666666','dreams','photo','Bake in Paris for a month','','{"s":"beach"}',.9,2),
 ('66666666-6666-4666-8666-666666666666','dreams','note','"Good bread takes time. So does a good life."','','{}',1,3),
 ('66666666-6666-4666-8666-666666666666','home','note','"A kitchen that smells like cardamom."','','{}',1,4),
 -- theo
 ('77777777-7777-4777-8777-777777777777','home','photo','A real garden','','{"s":"garden"}',1,0),
 ('77777777-7777-4777-8777-777777777777','dreams','photo','Seneca the dog','','{"s":"dog"}',1.1,1),
 ('77777777-7777-4777-8777-777777777777','career','photo','My own PT practice','','{"s":"clinic"}',.9,2),
 ('77777777-7777-4777-8777-777777777777','dreams','note','"Help people walk. Then walk the dog."','','{}',1,3),
 ('77777777-7777-4777-8777-777777777777','home','note','"Dinner outside all summer."','','{}',1,4),
 -- aisha
 ('88888888-8888-4888-8888-888888888888','career','photo','Immigration attorney','Bar exam July 2027.','{"s":"scales"}',1.1,0),
 ('88888888-8888-4888-8888-888888888888','home','photo','A house ten minutes from my parents','','{"s":"house","rf":"#7B4FD0"}',1,1),
 ('88888888-8888-4888-8888-888888888888','dreams','photo','Take my parents back to Dhaka','','{"s":"plane"}',.9,2),
 ('88888888-8888-4888-8888-888888888888','dreams','photo','A wedding with 400 people','My aunties insist.','{"s":"rings"}',.85,3),
 ('88888888-8888-4888-8888-888888888888','career','note','"Open a legal aid office in my hometown."','','{}',1,4)
on conflict do nothing;

-- ---------- timelines ----------
insert into public.timeline_entries (owner_id, track, year_label, title, note, plan, position) values
 ('11111111-1111-4111-8111-111111111111','best','2027','Finish NP program','',null,0),
 ('11111111-1111-4111-8111-111111111111','best','2028','Buy land outside Atlanta','',null,1),
 ('11111111-1111-4111-8111-111111111111','best','2030','Open a Saturday kids clinic','',null,2),
 ('11111111-1111-4111-8111-111111111111','worst','2027','Fail boards on the first try',null,'Retake in 3 months and keep my RN shifts.',0),
 ('11111111-1111-4111-8111-111111111111','worst','2029','Still renting',null,'Rent a house with a yard and start the garden anyway.',1),
 ('22222222-2222-4222-8222-222222222222','best','2027','Cabin finished','',null,0),
 ('22222222-2222-4222-8222-222222222222','best','2029','Launch my studio','',null,1),
 ('22222222-2222-4222-8222-222222222222','worst','2027','Cabin budget runs out',null,'Finish the shell, live simply, keep building slowly.',0),
 ('22222222-2222-4222-8222-222222222222','worst','2028','Permit delays push the roof to next year',null,'Frame the interior and finish in phases.',1),
 ('33333333-3333-4333-8333-333333333333','best','2027','Buy a 34-foot sailboat','',null,0),
 ('33333333-3333-4333-8333-333333333333','best','2028','Sabbatical year','',null,1),
 ('33333333-3333-4333-8333-333333333333','worst','2028','Cannot take the year off',null,'Sail every long weekend and do one big summer trip.',0),
 ('33333333-3333-4333-8333-333333333333','worst','2029','Boat needs more work than the survey said',null,'Do the refit myself over one winter.',1),
 ('44444444-4444-4444-8444-444444444444','best','2028','Raise $400k for the center','',null,0),
 ('44444444-4444-4444-8444-444444444444','best','2029','Open the doors','',null,1),
 ('44444444-4444-4444-8444-444444444444','worst','2028','Funding falls short',null,'Start in a rented church gym three nights a week.',0),
 ('44444444-4444-4444-8444-444444444444','worst','2029','Construction costs run over',null,'Open one court first and finish the second in phase two.',1),
 ('55555555-5555-4555-8555-555555555555','best','2027','Book deal signed','',null,0),
 ('55555555-5555-4555-8555-555555555555','best','2029','Move into a studio loft','',null,1),
 ('55555555-5555-4555-8555-555555555555','worst','2027','Every publisher passes',null,'Self-publish a small run and sell it at zine fairs.',0),
 ('55555555-5555-4555-8555-555555555555','worst','2028','Freelance work dries up',null,'Take a part-time design job and keep illustrating nights.',1),
 ('66666666-6666-4666-8666-666666666666','best','2027','Open the bakery','',null,0),
 ('66666666-6666-4666-8666-666666666666','best','2029','Apartment above the shop','',null,1),
 ('66666666-6666-4666-8666-666666666666','worst','2027','Lease falls through',null,'Run a pop-up at the farmers market and keep saving.',0),
 ('66666666-6666-4666-8666-666666666666','worst','2028','Build-out costs more than saved',null,'Open a smaller counter-service version first.',1),
 ('77777777-7777-4777-8777-777777777777','best','2028','Open my own clinic','',null,0),
 ('77777777-7777-4777-8777-777777777777','best','2030','Get Seneca','',null,1),
 ('77777777-7777-4777-8777-777777777777','worst','2028','Clinic loan denied',null,'Partner with an existing practice for two more years.',0),
 ('77777777-7777-4777-8777-777777777777','worst','2029','Practice lease costs too much',null,'See clients in a shared clinic space until the numbers work.',1),
 ('88888888-8888-4888-8888-888888888888','best','2027','Pass the bar','',null,0),
 ('88888888-8888-4888-8888-888888888888','best','2030','Open a legal aid office','',null,1),
 ('88888888-8888-4888-8888-888888888888','worst','2027','Do not pass the bar',null,'Retake in February and clerk in the meantime.',0),
 ('88888888-8888-4888-8888-888888888888','worst','2028','Law office startup costs more than expected',null,'Start as a solo practice with a few clinic days a week.',1)
on conflict do nothing;

-- ---------- a few support subscriptions so counts aren't zero ----------
insert into public.subscriptions (subscriber_id, owner_id, type, note) values
 ('22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111','support','Fellow builder. Rooting for you.'),
 ('44444444-4444-4444-8444-444444444444','11111111-1111-4111-8111-111111111111','support',null),
 ('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','support','A hand-built cabin is the dream.'),
 ('77777777-7777-4777-8777-777777777777','22222222-2222-4222-8222-222222222222','support',null),
 ('55555555-5555-4555-8555-555555555555','66666666-6666-4666-8666-666666666666','support','Your buns are going to be famous.'),
 ('88888888-8888-4888-8888-888888888888','33333333-3333-4333-8333-333333333333','support',null)
on conflict (subscriber_id, owner_id) do nothing;

-- ---------- demo super admin ----------
-- admin@visionmate.demo / demo1234 — signs into the moderation console (#admin)
with u(id, email) as (values
  ('99999999-9999-4999-8999-9999999999aa'::uuid,'admin@visionmate.demo'))
insert into auth.users
  (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
   raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
select '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated',
       u.email, crypt('demo1234', gen_salt('bf')), now(),
       '{"provider":"email","providers":["email"]}', '{}', now(), now()
from u
on conflict (id) do nothing;

with u(id, email) as (values
  ('99999999-9999-4999-8999-9999999999aa'::uuid,'admin@visionmate.demo'))
insert into auth.identities
  (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), u.id::text, u.id,
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
       'email', now(), now(), now()
from u
on conflict do nothing;

insert into public.profiles
  (id, name, age, city, gender, seeking, headline, bio, role)
values
 ('99999999-9999-4999-8999-9999999999aa','Admin',35,'Atlanta, GA','Non-binary','everyone',
  'Visionmate moderation','Keeps the community safe.','super')
on conflict (id) do update set role = 'super';

-- ---------- a sample open report so the moderation queue has content ----------
insert into public.reports (reporter_id, reported_id, reason, note)
select '66666666-6666-4666-8666-666666666666','44444444-4444-4444-8444-444444444444','content','One of the room photos looks like it has an address visible.'
where not exists (select 1 from public.reports where reporter_id = '66666666-6666-4666-8666-666666666666');
