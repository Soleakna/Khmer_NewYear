-- Archive dump made 2026-12-03 16:56 UTC
-- Your schemas, tables, functions, policies, triggers, grants and rows, plus storage bucket settings and policies.
-- No user accounts, no keys, no photo files. Email columns are replaced with placeholders.
begin;
set local check_function_bodies = off;
set local search_path = public, extensions;

create extension if not exists pgcrypto with schema extensions;
create extension if not exists "uuid-ossp" with schema extensions;

CREATE OR REPLACE FUNCTION public.is_reviewer()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.reviewers where user_id = (select auth.uid()));
$function$
;

CREATE OR REPLACE FUNCTION public.review_entry(entry_id uuid, decision text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_reviewer() then
    return false;
  end if;
  if decision not in ('published', 'returned') then
    return false;
  end if;
  update public.entries set status = decision
    where id = entry_id and status = 'pending';
  return found;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.entries_guard_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
  caller uuid := auth.uid();
  content_changed boolean;
BEGIN
  -- No signed-in user: only the dashboard (postgres) and server tools
  -- (service_role) may change entries.
  IF caller IS NULL THEN
    IF current_user IN ('postgres', 'service_role') THEN
      RETURN NEW;
    END IF;
    RAISE EXCEPTION 'Anonymous updates to entries are not allowed';
  END IF;

  -- True when anything other than status changed (title, owner, photo, ...).
  content_changed :=
    (to_jsonb(NEW) - 'status') IS DISTINCT FROM (to_jsonb(OLD) - 'status');

  -- Owner branch. This applies to contributors AND reviewers who own the row.
  -- Being a reviewer gives no right to publish or return your own entry.
  IF caller = OLD.owner THEN
    IF NEW.owner IS DISTINCT FROM OLD.owner THEN
      RAISE EXCEPTION 'The owner of an entry cannot be changed';
    END IF;
    -- Applies to reviewers too: a reviewer's own entry must go through another
    -- reviewer. Any edit by the owner sends the entry back to 'pending'.
    IF NEW.status IS DISTINCT FROM 'pending' THEN
      RAISE EXCEPTION 'You cannot publish or return your own entry. Another reviewer must do it';
    END IF;
    RETURN NEW;
  END IF;

  -- Non-owner branch: only reviewers may change someone else's entry.
  IF NOT public.is_reviewer() THEN
    RAISE EXCEPTION 'Only the owner or a reviewer can change this entry';
  END IF;

  -- Reviewers must not edit another user's content.
  IF content_changed THEN
    RAISE EXCEPTION 'Reviewers may only change the status of entries they do not own';
  END IF;

  -- Reviewers may only publish or return.
  IF NEW.status NOT IN ('published', 'returned') THEN
    RAISE EXCEPTION 'Reviewers may only set status to published or returned';
  END IF;

  RETURN NEW;
END;
$function$
;

create table public.entries (
  id uuid default gen_random_uuid() not null,
  created_at timestamp with time zone default now() not null,
  owner uuid not null,
  title text not null,
  slug text,
  description text,
  image text,
  contributor text,
  place text,
  photo text,
  status text default 'pending'::text not null,
  description_km text,
  constraint entries_pkey PRIMARY KEY (id)
);

create table public.reviewers (
  user_id uuid not null,
  constraint reviewers_pkey PRIMARY KEY (user_id)
);

insert into public.entries (id, created_at, owner, title, slug, description, image, contributor, place, photo, status, description_km) overriding system value select id, created_at, owner, title, slug, description, image, contributor, place, photo, status, description_km from json_populate_recordset(null::public.entries, '[{"id":"b7bce1be-adc0-4a23-9da9-5385e4b28beb","created_at":"2026-09-25T02:48:49.247707+00:00","owner":"3d5213b7-6178-4669-a371-9c09956da262","title":"Poun Phnom Khsach (ពួនភ្នំខ្សាច់)","slug":"poun-phnom-khsach","description":"Sand mountain building, done at pagodas across the country during Khmer New Year.","image":"https://kptmedia.ap-south-1.linodeobjects.com/uploads/2025/04/image-1385.png","contributor":"My community","place":"Kbal Trach village, Kratie province","photo":null,"status":"published","description_km":"ការពួនភ្នំខ្សាច់ធ្វើឡើងនៅតាមវត្តអារាមនានាទូទាំងប្រទេសក្នុងអំឡុងពេលបុណ្យចូលឆ្នាំថ្មីប្រពៃណីខ្មែរ។"}, 
 {"id":"f9bbc8c0-afcc-4595-a9b3-8a322e7ae058","created_at":"2026-09-25T02:48:49.247707+00:00","owner":"3d5213b7-6178-4669-a371-9c09956da262","title":"Water Blessing (ស្រោចទឹក)","slug":"water-blessing","description":"Children and grandchildren pour water on their grandparents to ask for blessing.","image":"https://media.licdn.com/dms/image/v2/C5612AQE1t9ojT27iiA/article-cover_image-shrink_720_1280/article-cover_image-shrink_720_1280/0/1619765283941?e=2147483647&v=beta&t=UoOvbJzHDRwNlfabl-k_FhOeku-zgOCbaDRedbq_6nw","contributor":"My family and villagers","place":"Kbal Trach village, Kratie province","photo":null,"status":"published","description_km":"កូនចៅចាក់ទឹកលើជីដូនជីតាដើម្បីសុំពរជ័យ។"}, 
 {"id":"362bcd67-fcd8-48c5-90bd-77cdcc20dbf5","created_at":"2026-09-25T02:48:49.247707+00:00","owner":"3d5213b7-6178-4669-a371-9c09956da262","title":"Num Ansom (នំអន្សម)","slug":"num-ansom","description":"Sticky rice cake wrapped in banana leaf, made by families in the days before Khmer New Year.","image":"https://encrypted-tbn0.gstatic.com/images?q=tbn:ANd9GcRmSntUfnKvf3_Krlh2umY_3KcJW0ZpZuQma9XL6WM2LEOzMgmevYtXZsE&s=10","contributor":"My village community","place":"Kbal Trach village, Kratie province","photo":null,"status":"published","description_km":"នំអន្សម​ ជានំអង្ករដំណើបខ្ចប់ស្លឹកចេក ដែលគ្រួសារនានាធ្វើឡើងនៅពីរបីថ្ងៃមុនបុណ្យចូលឆ្នាំខ្មែរ។"}, 
 {"id":"0bb691cc-8c3d-4bb2-b3a4-25333bfb844f","created_at":"2026-09-25T02:48:49.247707+00:00","owner":"3d5213b7-6178-4669-a371-9c09956da262","title":"Day 1: Maha Songkran (មហាសង្រ្កាន្ត)","slug":"day-1-maha-songkran","description":"Maha Songkran​  is the first day of Khmer New Year. The welcoming of the New Year and the descent of the new celestial angel.","image":"https://innoviet.com/upload/2022/Soc_Trang.jpg","contributor":"My family","place":"Kbal Trach village, Kratie province","photo":null,"status":"published","description_km":"មហាសង្រ្កាន្ត គឺជាថ្ងៃទីមួយនៃការចូលឆ្នាំថ្មី ទទួលអំណរឆ្នាំថ្មី និងការយាងចុះមកនៃទេវតាឆ្នាំថ្មី។"}, 
 {"id":"e89ebb95-9ed2-4450-8b06-83a2b069b476","created_at":"2026-10-02T09:19:14.743424+00:00","owner":"3d5213b7-6178-4669-a371-9c09956da262","title":"Teanh Prot (ទាញព្រ័ត្រ)","slug":"tug-of-war","description":"Teanh Prot is when two teams pull a rope in the opposite direction. The team that manages to pull the second point on the rope from the red mark over the centre line wins the game.","image":null,"contributor":"My famaly","place":"Kbal Trach","photo":"https://hosnikcpmrzvwzidcqzt.supabase.co/storage/v1/object/public/photos/3d5213b7-6178-4669-a371-9c09956da262/be0bd7f3-6efc-497c-8b9c-aae77e303d81.jpg","status":"published","description_km":"ទាញព្រ័ត្រ គឺជាសកម្មភាពដែលក្រុមពីរទាញខ្សែពួរក្នុងទិសដៅផ្ទុយគ្នា។ ក្រុមណាដែលអាចទាញចំណុចទីពីរនៅលើខ្សែពួរ (គិតពីសញ្ញាពណ៌ក្រហម) ឱ្យឆ្លងផុតខ្សែបន្ទាត់កណ្តាលបាន ក្រុមនោះនឹងក្លាយជាអ្នកឈ្នះ។"}, 
 {"id":"41e79e1b-fc67-4fc1-913a-ecc927c839d6","created_at":"2026-09-25T02:48:49.247707+00:00","owner":"3d5213b7-6178-4669-a371-9c09956da262","title":"Day 3: Vearak Loeng Sak (វិរៈឡើងស័ក)","slug":"day-3-vearak-loeng-sak","description":"The official start of the new solar year and a time for spiritual cleansing.","image":"https://english.news.cn/20240417/b5a236e96fa545ca91683de34983c705/20240417b5a236e96fa545ca91683de34983c705_ChkhgeE007015_20240417_CBMFN0A008.jpg","contributor":"My family","place":"Kbal Trach village, Kratie province","photo":null,"status":"published","description_km":"វិរៈឡើងស័កគឺជាការចាប់ផ្តើមជាផ្លូវការនៃឆ្នាំសូរ្យគតិថ្មី និងជាពេលវេលាសម្រាប់ការជម្រះចិត្តវិញ្ញាណ។"}, 
 {"id":"21fc4b82-bf75-4773-94f6-4b6972b05483","created_at":"2026-10-23T10:42:04.474869+00:00","owner":"b6f5f00b-a768-4c5a-9ce0-0edb72565905","title":"Leak Kanseng (ល្បែងលាក់កន្សែង)","slug":"leak-kanseng","description":"Leak Kon Saeng or Scarf Hidden Game is a kind of game that ancient Khmer children are often played as a recreation during the nighttime (under the moonlight), during the Khmer New Year season, or in between their free time.","image":null,"contributor":"Villagers","place":"Kbal Trach Village","photo":"https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEgN9N12jJebiYF5vzaoRb52n1XBH9b30ZfZeuBoXhKNc0Y-eaOIQX04nsOcsG6d6BZwGD28ZS6lwH2kjzfU-J_vC3ZMyQGqWdL2Q4fo5CqXT_ixGdLF49KuOf6tnRdUDHiN32BBQmD3E_I4/s1600/leak+kansang.jpg","status":"published","description_km":"លាក់កន្សែង គឺជាល្បែងមួយប្រភេទដែលកុមារខ្មែរពីបុរាណនិយមលេងកម្សាន្តនៅពេលយប់ (ក្រោមពន្លឺព្រះចន្ទ) ក្នុងអំឡុងពេលបុណ្យចូលឆ្នាំខ្មែរ ឬក្នុងពេលទំនេរពីការងារផ្សេងៗ។"}, 
 {"id":"b26a15e9-83e4-41ca-86e4-7806ce81f319","created_at":"2026-10-19T16:03:48.462487+00:00","owner":"3d5213b7-6178-4669-a371-9c09956da262","title":"Bos Angkunh (ល្បែងបោះអង្គញ់)","slug":"bos-anfkunh","description":"Bos Angkunh is a traditional Khmer folk game played during the Khmer New Year in public spaces, pagodas, and school grounds.","image":null,"contributor":"Villagers","place":"Pagodas","photo":"https://files.intocambodia.com/uploads/d4c3713a-597e-407b-b5b5-43867804d681.jpg","status":"published","description_km":"បោះអង្គុញ គឺជាល្បែងប្រជាប្រិយខ្មែរមួយប្រភេទ ដែលគេលេងក្នុងឱកាសបុណ្យចូលឆ្នាំថ្មីប្រពៃណីជាតិ នៅតាមទីសាធារណៈ វត្តអារាម និងបរិវេណសាលារៀន។"}, 
 {"id":"d2a552b7-f1b6-4969-8967-5ee7437dad0a","created_at":"2026-11-01T15:48:12.124574+00:00","owner":"b6f5f00b-a768-4c5a-9ce0-0edb72565905","title":"Trot dance (របាំត្រុដិ)","slug":"robam-trot","description":"The Trot dance (known in Khmer as Robam Trot or Troddi, របាំត្រុដិ) is a famous traditional Cambodian folk dance performed during the Choul Chnam Thmey (Khmer New Year) festival to ward off bad luck, chase away evil spirits, and welcome good fortune.","image":null,"contributor":"My neighbor","place":"Kratie Province","photo":"https://encrypted-tbn0.gstatic.com/images?q=tbn:ANd9GcTinRVBX0AqleeQjTcvKSbnjDK_noF7BoSxCSEt526-9ohnmHgAOYORm8I3&s=10","status":"pending","description_km":null}, 
 {"id":"52dcea2d-00e4-4d73-849a-41a90d59aaa1","created_at":"2026-11-03T02:23:10.59103+00:00","owner":"b83e1d0b-7f9a-45ad-9c5f-d068794f6f8f","title":"Testing","slug":"testingg","description":"testttttttttttttt","image":null,"contributor":"Ara","place":"Aupp","photo":"https://hosnikcpmrzvwzidcqzt.supabase.co/storage/v1/object/public/photos/b83e1d0b-7f9a-45ad-9c5f-d068794f6f8f/d9de03d6-8984-4dab-afe8-eaf1e8ad8a27.png","status":"returned","description_km":null}, 
 {"id":"e7aabd66-c095-44f3-8e40-18f958f9ce6f","created_at":"2026-09-25T02:48:49.247707+00:00","owner":"3d5213b7-6178-4669-a371-9c09956da262","title":"Day 2: Virak Vanabat (វារៈវ័នបត)","slug":"day-2-virak-vanabat","description":"Virak Vanabat is a day dedicated to charity, gratitude, and family unity. Children give gifts, clothes, or money to their parents and grandparents.","image":"https://www.cuindependent.com/wp-content/uploads/2025/12/Cambodian-New-Year-Traditions-and-Cultural-Practices.png","contributor":"My family","place":"Kbal Trach village, Kratie province","photo":null,"status":"published","description_km":"វារៈវ័នបត ជាថ្ងៃដែលឧទ្ទិសដល់ការធ្វើទាន ការដឹងគុណ និងភាពស្អិតរមួតក្នុងគ្រួសារ។ កូនចៅជូនអំណោយ សម្លៀកបំពាក់ ឬប្រាក់ដល់ឪពុកម្តាយ និងជីដូនជីតា។"}, 
 {"id":"c5b6850f-9b07-4a1f-adb2-477aaa43135a","created_at":"2026-10-27T02:49:37.998526+00:00","owner":"b6f5f00b-a768-4c5a-9ce0-0edb72565905","title":"Chol Chhoung New (ចោលឈូង)","slug":"chol-chhoung","description":"Chol Chhoung is a traditional Cambodian game played during Khmer New Year where two teams, typically divided by gender, stand facing each other and throw a knotted scarf ball (Chhoung) back and forth. If a player catches the ball, they hurl it at an opponent to try and hit them; if successful, the hit player''s team must perform a traditional dance to retrieve the ball while the other team sings and teases them.","image":null,"contributor":"My grandmother","place":"Kbal Trach Village","photo":"https://files.intocambodia.com/uploads/9bb4b6d3-40a5-4df2-a69e-23b42f1f38c7.jpg","status":"published","description_km":"ចោលឈូង គឺជាល្បែងប្រពៃណីខ្មែរមួយដែលលេងក្នុងឱកាសបុណ្យចូលឆ្នាំថ្មី។ នៅក្នុងល្បែងនេះ អ្នកលេងត្រូវបានបែងចែកជាពីរក្រុម (ជាធម្មតាគឺក្រុមបុរស និងក្រុមនារី) ដោយឈរទល់មុខគ្នា ហើយគប់បាល់ដែលធ្វើពីក្រមា ឬក្រណាត់ចងជាដុំ (ឈូង) ទៅមកដាក់គ្នា។ ប្រសិនបើអ្នកលេងណាម្នាក់ចាប់បានឈូងនោះ គេនឹងគប់ទៅរកក្រុមម្ខាងទៀតដើម្បីឱ្យត្រូវអ្នកលេងណាម្នាក់ក្នុងក្រុមនោះ។ ប្រសិនបើគប់ត្រូវ ក្រុមរបស់អ្នកដែលត្រូវឈូងនោះ ត្រូវតែរាំតាមរបាំប្រពៃណីដើម្បីទៅយកឈូងនោះមកវិញ ខណៈដែលក្រុមម្ខាងទៀតច្រៀងលេងសើច ឬឌឺដងដាក់ពួកគេ។"}, 
 {"id":"00f5ab6f-bd75-4c25-881a-a65d1832015f","created_at":"2026-11-22T15:14:28.724046+00:00","owner":"b6f5f00b-a768-4c5a-9ce0-0edb72565905","title":"Romvong New","slug":"romvong","description":"Romvong (រាំវង់) means “dancing in a circle” in Khmer. It is one of the most popular traditional folk dances in Cambodia. It comes from ancient Khmer traditions and is a slow group dance. People usually dance Romvong during special celebrations, especially Khmer New Year.","image":null,"contributor":"Ms Sokhean","place":"Kbal Trach Village","photo":"https://dm5z1nnus5lew.cloudfront.net/bdqcff862a2rczhvmy0h62aao13q","status":"published","description_km":"រាំវង់ មានន័យថាការរាំជារង្វង់ គឺជារបាំប្រពៃណីដ៏ពេញនិយមបំផុតមួយនៅក្នុងប្រទេសកម្ពុជា។ របាំនេះមានប្រភពមកពីប្រពៃណីខ្មែរបុរាណ ហើយជាប្រភេទរបាំដែលមានចង្វាក់យឺត។ ជាទូទៅ ប្រជាជនតែងរាំវង់នៅក្នុងពិធីអបអរសាទរពិសេសនានា ជាពិសេសគឺនៅក្នុងពិធីបុណ្យចូលឆ្នាំថ្មីប្រពៃណីខ្មែរ។"}, 
 {"id":"c296a194-ea73-4121-ba93-c04adcc54490","created_at":"2026-11-22T12:25:29.909485+00:00","owner":"b6f5f00b-a768-4c5a-9ce0-0edb72565905","title":"Saravan (សារ៉ាវ៉ាន់)","slug":"saravan","description":"Saravan is a popular Cambodian musical rhythm and folk dance commonly enjoyed at traditional festivals, weddings, and social gatherings, often alongside other folk dances like Romvong, Romkbach, and Lam Leav. Unlike Romvong, where dancers walk in a circle, Saravan is performed in pairs standing in one spot, stepping forward and backward while coordinating hand, body, and head movements to the lively and joyful beat of the music.","image":null,"contributor":"Ms Sokhean","place":"Kbal Trach Village","photo":"https://hosnikcpmrzvwzidcqzt.supabase.co/storage/v1/object/public/photos/b6f5f00b-a768-4c5a-9ce0-0edb72565905/da944bcc-19b8-4e13-be1d-a2911abbbcca.png","status":"pending","description_km":"សារ៉ាវ៉ាន់ គឺជាចង្វាក់ភ្លេង និងរបាំប្រជាប្រិយកម្ពុជាដ៏ពេញនិយមមួយ ដែលគេនិយមរាំលេងកម្សាន្តនៅតាមពិធីបុណ្យប្រពៃណី ពិធីមង្គលការ និងកម្មវិធីជួបជុំផ្សេងៗ ជាញឹកញាប់រួមគ្នាជាមួយចង្វាក់ប្រជាប្រិយផ្សេងទៀតដូចជា រាំវង់ រាំក្បាច់ និងឡាំលាវ។ របាំនេះមានលក្ខណៈរាំជាគូៗដោយឈរនៅមួយកន្លែង រំកិលទៅមុខ និងថយក្រោយ ជាជាងការដើរជាវង់មូលដូចរាំវង់ ព្រមទាំងប្រើចលនាដៃ ដងខ្លួន និងក្បាលសម្របគ្នាទៅតាមចង្វាក់ភ្លេងដែលរស់រវើក និងសប្បាយរីករាយ។"}, 
 {"id":"db754b06-e953-488d-8fc7-a72c0b2b4628","created_at":"2026-11-22T12:28:02.598333+00:00","owner":"b6f5f00b-a768-4c5a-9ce0-0edb72565905","title":"Test","slug":"test","description":"testtttttttttttttttttttttt","image":null,"contributor":"koko","place":"koko","photo":"https://hosnikcpmrzvwzidcqzt.supabase.co/storage/v1/object/public/photos/b6f5f00b-a768-4c5a-9ce0-0edb72565905/60b2260c-e14a-43a7-bf77-af663ee6ff0e.png","status":"returned","description_km":null}, 
 {"id":"a9204c78-d33c-4ef6-a7ff-2d302d460012","created_at":"2026-11-22T12:30:26.190233+00:00","owner":"b6f5f00b-a768-4c5a-9ce0-0edb72565905","title":"Test 404","slug":"test-1","description":"Test for final Demo","image":null,"contributor":"me","place":"my house","photo":"https://hosnikcpmrzvwzidcqzt.supabase.co/storage/v1/object/public/photos/b6f5f00b-a768-4c5a-9ce0-0edb72565905/f650d54b-7f74-430a-bc67-1c6efcadd1c6.png","status":"returned","description_km":null}, 
 {"id":"3261c7ea-af45-4fe1-acf5-78a3891f2b3e","created_at":"2026-10-23T02:14:48.288628+00:00","owner":"b6f5f00b-a768-4c5a-9ce0-0edb72565905","title":"Beat the pot (វាយក្អម)","slug":"veay-kaom","description":"Beat the pot (veay k''aom) is the most popular game during the Cambodian New Year holidays. Thin clay pots with flour and a small prize are hung on a rope between trees. The aim of the game is to smash one of the pots with a stick while blindfolded. The player follows the direction of the screaming crowd and tries to find the right position to hit the pot.","image":null,"contributor":"My mother and father","place":"Pagodas","photo":"https://cdn.sabay.com/cdn/media.sabay.com/media/Commercial/Social-Album/Social-74/Orkide/5ca62827149c4_1554393120_medium.jpg","status":"published","description_km":"វាយក្អម គឺជាល្បែងដ៏ពេញនិយមបំផុតមួយនៅក្នុងឱកាសបុណ្យចូលឆ្នាំថ្មីប្រពៃណីជាតិខ្មែរ។ ក្អមដីដែលមានសភាពស្តើង ខាងក្នុងមានដាក់ម្សៅ និងរង្វាន់តូចៗមួយចំនួន ត្រូវបានគេចងព្យួរនឹងដើមឈើ។ គោលបំណងនៃល្បែងនេះ គឺអ្នកលេងត្រូវបិទភ្នែក រួចប្រើដំបងវាយក្អមទាំងនោះឱ្យបែក។ អ្នកលេងត្រូវស្តាប់ការណែនាំពីមនុស្សដែលកំពុងស្រែកប្រាប់ទិសដៅ ដើម្បីស្វែងរកទីតាំងឱ្យចំក្អមនោះ។"}]');

insert into public.reviewers (user_id) overriding system value select user_id from json_populate_recordset(null::public.reviewers, '[{"user_id":"3d5213b7-6178-4669-a371-9c09956da262"}]');

alter table public.entries add constraint entries_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'published'::text, 'returned'::text]))) NOT VALID;
alter table public.entries add constraint entries_owner_fkey FOREIGN KEY (owner) REFERENCES auth.users(id) NOT VALID;
alter table public.reviewers add constraint reviewers_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) NOT VALID;

alter table public.entries enable row level security;
alter table public.reviewers enable row level security;

drop policy if exists "Users can delete their own entries" on public.entries;
create policy "Users can delete their own entries" on public.entries as PERMISSIVE for DELETE to public
  using ((auth.uid() = owner));

drop policy if exists "Users can insert their own entries" on public.entries;
create policy "Users can insert their own entries" on public.entries as PERMISSIVE for INSERT to public
  with check (((auth.uid() = owner) AND (status = 'pending'::text)));

drop policy if exists "anyone can read published entries" on public.entries;
create policy "anyone can read published entries" on public.entries as PERMISSIVE for SELECT to anon, authenticated
  using ((status = 'published'::text));

drop policy if exists "owners add their own entries" on public.entries;
create policy "owners add their own entries" on public.entries as PERMISSIVE for INSERT to authenticated
  with check (((( SELECT auth.uid() AS uid) = owner) AND (status = 'pending'::text)));

drop policy if exists "owners can read their own entries" on public.entries;
create policy "owners can read their own entries" on public.entries as PERMISSIVE for SELECT to authenticated
  using ((( SELECT auth.uid() AS uid) = owner));

drop policy if exists "owners delete their own entries" on public.entries;
create policy "owners delete their own entries" on public.entries as PERMISSIVE for DELETE to public
  using ((auth.uid() = owner));

drop policy if exists "owners edit their own entries" on public.entries;
create policy "owners edit their own entries" on public.entries as PERMISSIVE for UPDATE to authenticated
  using ((( SELECT auth.uid() AS uid) = owner))
  with check (((( SELECT auth.uid() AS uid) = owner) AND (status = 'pending'::text)));

drop policy if exists "reviewers can read all entries" on public.entries;
create policy "reviewers can read all entries" on public.entries as PERMISSIVE for SELECT to authenticated
  using (( SELECT is_reviewer() AS is_reviewer));

drop policy if exists "reviewers review entries" on public.entries;
create policy "reviewers review entries" on public.entries as PERMISSIVE for UPDATE to authenticated
  using (( SELECT is_reviewer() AS is_reviewer))
  with check ((( SELECT is_reviewer() AS is_reviewer) AND (status = ANY (ARRAY['published'::text, 'returned'::text]))));

drop policy if exists "contributors delete their own photos" on storage.objects;
create policy "contributors delete their own photos" on storage.objects as PERMISSIVE for DELETE to authenticated
  using (((bucket_id = 'photos'::text) AND ((storage.foldername(name))[1] = ( SELECT (auth.uid())::text AS uid))));

drop policy if exists "contributors upload into their own folder" on storage.objects;
create policy "contributors upload into their own folder" on storage.objects as PERMISSIVE for INSERT to authenticated
  with check (((bucket_id = 'photos'::text) AND ((storage.foldername(name))[1] = ( SELECT (auth.uid())::text AS uid))));

CREATE TRIGGER entries_guard_update BEFORE UPDATE ON public.entries FOR EACH ROW EXECUTE FUNCTION entries_guard_update();

revoke all on table public.entries from anon, authenticated;
grant maintain, select on table public.entries to anon;
grant delete, insert, maintain, select, update on table public.entries to authenticated;
revoke all on table public.reviewers from anon, authenticated;
grant maintain on table public.reviewers to anon;
grant maintain, select on table public.reviewers to authenticated;

revoke all on function is_reviewer() from public, anon, authenticated;
grant execute on function is_reviewer() to authenticated;
revoke all on function review_entry(uuid,text) from public, anon, authenticated;
grant execute on function review_entry(uuid,text) to authenticated;
revoke all on function entries_guard_update() from public, anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('photos', 'photos', 't', '5242880', '{image/jpeg,image/png,image/webp}') on conflict (id) do nothing;

commit;