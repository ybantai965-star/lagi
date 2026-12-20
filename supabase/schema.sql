-- Jalankan di Supabase Dashboard > SQL Editor; dapat dijalankan ulang untuk memperbarui skema dan batas bucket.
-- Semua akses arsip melewati Edge Function; tabel dan bucket tidak dibuka ke anon.
create table if not exists public.archive_stories (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 100),
  body text not null check (char_length(body) between 1 and 5000),
  created_at timestamptz not null default now()
);
alter table public.archive_stories enable row level security;
revoke all on public.archive_stories from anon, authenticated;
grant all on public.archive_stories to service_role;

create table if not exists public.archive_photos (
  id uuid primary key default gen_random_uuid(),
  object_name text not null unique,
  caption text not null default '' check (char_length(caption) <= 200),
  created_at timestamptz not null default now()
);
alter table public.archive_photos enable row level security;
revoke all on public.archive_photos from anon, authenticated;
grant all on public.archive_photos to service_role;

create table if not exists public.archive_videos (
  id uuid primary key default gen_random_uuid(),
  object_name text not null unique,
  caption text not null default '' check (char_length(caption) <= 200),
  content_type text not null check (content_type in ('video/mp4', 'video/webm', 'video/quicktime', 'video/3gpp')),
  upload_expires_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.archive_videos add column if not exists upload_expires_at timestamptz;
alter table public.archive_videos enable row level security;
revoke all on public.archive_videos from anon, authenticated;
grant all on public.archive_videos to service_role;

create or replace function public.archive_reserve_video(p_caption text, p_content_type text)
returns table (id uuid, object_name text)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  video_id uuid := gen_random_uuid();
  caption_value text := trim(coalesce(p_caption, ''));
  extension_value text := case p_content_type
    when 'video/webm' then 'webm'
    when 'video/quicktime' then 'mov'
    when 'video/3gpp' then '3gp'
    else 'mp4'
  end;
begin
  if char_length(caption_value) > 200 then
    raise exception 'Caption video maksimal 200 karakter.';
  end if;
  if p_content_type not in ('video/mp4', 'video/webm', 'video/quicktime', 'video/3gpp') then
    raise exception 'Format video tidak didukung.';
  end if;

  perform pg_advisory_xact_lock(hashtext('archive_videos_limit')::bigint);
  delete from public.archive_videos where upload_expires_at <= now();
  if (select count(*) from public.archive_videos) >= 2 then
    raise exception 'Arsip sudah mencapai batas maksimal 2 video.';
  end if;

  insert into public.archive_videos (id, object_name, caption, content_type, upload_expires_at)
  values (video_id, video_id::text || '.' || extension_value, caption_value, p_content_type, now() + interval '2 hours');

  return query select video_id, video_id::text || '.' || extension_value;
end;
$$;
revoke all on function public.archive_reserve_video(text, text) from public, anon, authenticated;
grant execute on function public.archive_reserve_video(text, text) to service_role;

create or replace function public.archive_confirm_video_upload(p_video_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.archive_videos
  set upload_expires_at = null
  where id = p_video_id and upload_expires_at > now();
  if not found then
    raise exception 'Upload video tidak ditemukan atau sudah kedaluwarsa.';
  end if;
end;
$$;
revoke all on function public.archive_confirm_video_upload(uuid) from public, anon, authenticated;
grant execute on function public.archive_confirm_video_upload(uuid) to service_role;

create table if not exists public.secret_rooms (
  id uuid primary key default gen_random_uuid(),
  password_key text not null unique,
  password_salt text not null,
  password_hash text not null,
  created_at timestamptz not null default now()
);
alter table public.secret_rooms enable row level security;
revoke all on public.secret_rooms from anon, authenticated;
grant all on public.secret_rooms to service_role;

create table if not exists public.secret_room_stories (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.secret_rooms(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 100),
  body text not null check (char_length(body) between 1 and 5000),
  created_at timestamptz not null default now()
);
alter table public.secret_room_stories
  add column if not exists theme text not null default 'aurora'
  check (theme in ('aurora', 'sunset', 'sakura', 'ocean', 'lavender', 'emerald', 'golden', 'rose', 'midnight', 'celestial'));
alter table public.secret_room_stories enable row level security;
revoke all on public.secret_room_stories from anon, authenticated;
grant all on public.secret_room_stories to service_role;

create table if not exists public.secret_room_photos (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.secret_rooms(id) on delete cascade,
  object_name text not null unique,
  caption text not null default '' check (char_length(caption) <= 200),
  created_at timestamptz not null default now()
);
alter table public.secret_room_photos enable row level security;
revoke all on public.secret_room_photos from anon, authenticated;
grant all on public.secret_room_photos to service_role;

create table if not exists public.secret_room_videos (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.secret_rooms(id) on delete cascade,
  object_name text not null unique,
  caption text not null default '' check (char_length(caption) <= 200),
  content_type text not null check (content_type in ('video/mp4', 'video/webm', 'video/quicktime', 'video/3gpp')),
  upload_expires_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.secret_room_videos add column if not exists upload_expires_at timestamptz;
alter table public.secret_room_videos enable row level security;
revoke all on public.secret_room_videos from anon, authenticated;
grant all on public.secret_room_videos to service_role;

create or replace function public.archive_reserve_secret_room_video(p_room_id uuid, p_caption text, p_content_type text)
returns table (id uuid, object_name text)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  video_id uuid := gen_random_uuid();
  caption_value text := trim(coalesce(p_caption, ''));
  extension_value text := case p_content_type
    when 'video/webm' then 'webm'
    when 'video/quicktime' then 'mov'
    when 'video/3gpp' then '3gp'
    else 'mp4'
  end;
begin
  if char_length(caption_value) > 200 then
    raise exception 'Caption video maksimal 200 karakter.';
  end if;
  if p_content_type not in ('video/mp4', 'video/webm', 'video/quicktime', 'video/3gpp') then
    raise exception 'Format video tidak didukung.';
  end if;
  if not exists (select 1 from public.secret_rooms where secret_rooms.id = p_room_id) then
    raise exception 'Ruang rahasia tidak ditemukan.';
  end if;

  perform pg_advisory_xact_lock(hashtext('secret_room_videos:' || p_room_id::text)::bigint);
  delete from public.secret_room_videos
  where room_id = p_room_id and upload_expires_at <= now();
  if (select count(*) from public.secret_room_videos where room_id = p_room_id) >= 1 then
    raise exception 'Ruang ini sudah mencapai batas maksimal 1 video.';
  end if;

  insert into public.secret_room_videos (id, room_id, object_name, caption, content_type, upload_expires_at)
  values (video_id, p_room_id, video_id::text || '.' || extension_value, caption_value, p_content_type, now() + interval '2 hours');

  return query select video_id, video_id::text || '.' || extension_value;
end;
$$;
revoke all on function public.archive_reserve_secret_room_video(uuid, text, text) from public, anon, authenticated;
grant execute on function public.archive_reserve_secret_room_video(uuid, text, text) to service_role;

create or replace function public.archive_confirm_secret_room_video_upload(p_video_id uuid, p_room_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  perform pg_advisory_xact_lock(hashtext('secret_room_videos:' || p_room_id::text)::bigint);
  update public.secret_room_videos
  set upload_expires_at = null
  where id = p_video_id and room_id = p_room_id and upload_expires_at > now();
  if not found then
    raise exception 'Upload video tidak ditemukan atau sudah kedaluwarsa.';
  end if;
end;
$$;
revoke all on function public.archive_confirm_secret_room_video_upload(uuid, uuid) from public, anon, authenticated;
grant execute on function public.archive_confirm_secret_room_video_upload(uuid, uuid) to service_role;

create or replace function public.archive_reserve_secret_room_photo(p_room_id uuid, p_caption text)
returns table (id uuid, object_name text)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  photo_id uuid := gen_random_uuid();
  caption_value text := trim(coalesce(p_caption, ''));
begin
  if char_length(caption_value) > 200 then
    raise exception 'Caption foto maksimal 200 karakter.';
  end if;
  if not exists (select 1 from public.secret_rooms where secret_rooms.id = p_room_id) then
    raise exception 'Ruang rahasia tidak ditemukan.';
  end if;

  perform pg_advisory_xact_lock(hashtext('secret_room_photos:' || p_room_id::text)::bigint);
  if (select count(*) from public.secret_room_photos where room_id = p_room_id) >= 20 then
    raise exception 'Ruang ini sudah mencapai batas maksimal 20 foto.';
  end if;

  insert into public.secret_room_photos (id, room_id, object_name, caption)
  values (photo_id, p_room_id, photo_id::text || '.jpg', caption_value);

  return query select photo_id, photo_id::text || '.jpg';
end;
$$;
revoke all on function public.archive_reserve_secret_room_photo(uuid, text) from public, anon, authenticated;
grant execute on function public.archive_reserve_secret_room_photo(uuid, text) to service_role;

create or replace function public.archive_reserve_photo(p_caption text)
returns table (id uuid, object_name text)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  photo_id uuid := gen_random_uuid();
  caption_value text := trim(coalesce(p_caption, ''));
begin
  if char_length(caption_value) > 200 then
    raise exception 'Caption foto maksimal 200 karakter.';
  end if;

  perform pg_advisory_xact_lock(hashtext('archive_photos_limit')::bigint);
  if (select count(*) from public.archive_photos) >= 20 then
    raise exception 'Arsip sudah mencapai batas maksimal 20 foto.';
  end if;

  insert into public.archive_photos (id, object_name, caption)
  values (photo_id, photo_id::text || '.jpg', caption_value);

  return query select photo_id, photo_id::text || '.jpg';
end;
$$;
revoke all on function public.archive_reserve_photo(text) from public, anon, authenticated;
grant execute on function public.archive_reserve_photo(text) to service_role;

create table if not exists public.archive_pin_attempts (
  ip_hash text primary key,
  window_started_at timestamptz not null default now(),
  failed_attempts integer not null default 0
);
alter table public.archive_pin_attempts enable row level security;
revoke all on public.archive_pin_attempts from anon, authenticated;
grant all on public.archive_pin_attempts to service_role;

create or replace function public.archive_ip_is_blocked(p_ip_hash text)
returns boolean
language sql
security definer
set search_path = public, pg_temp
as $$
  select coalesce((
    select failed_attempts >= 5 and window_started_at > now() - interval '15 minutes'
    from public.archive_pin_attempts
    where ip_hash = p_ip_hash
  ), false);
$$;

create or replace function public.archive_record_pin_failure(p_ip_hash text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.archive_pin_attempts (ip_hash, window_started_at, failed_attempts)
  values (p_ip_hash, now(), 1)
  on conflict (ip_hash) do update
  set failed_attempts = case
        when public.archive_pin_attempts.window_started_at <= now() - interval '15 minutes' then 1
        else public.archive_pin_attempts.failed_attempts + 1
      end,
      window_started_at = case
        when public.archive_pin_attempts.window_started_at <= now() - interval '15 minutes' then now()
        else public.archive_pin_attempts.window_started_at
      end;
end;
$$;

create or replace function public.archive_clear_pin_failures(p_ip_hash text)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  delete from public.archive_pin_attempts where ip_hash = p_ip_hash;
$$;

revoke all on function public.archive_ip_is_blocked(text) from public, anon, authenticated;
revoke all on function public.archive_record_pin_failure(text) from public, anon, authenticated;
revoke all on function public.archive_clear_pin_failures(text) from public, anon, authenticated;
grant execute on function public.archive_ip_is_blocked(text) to service_role;
grant execute on function public.archive_record_pin_failure(text) to service_role;
grant execute on function public.archive_clear_pin_failures(text) to service_role;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('kenangan', 'kenangan', false, 52428800, array['image/jpeg', 'video/mp4', 'video/webm', 'video/quicktime', 'video/3gpp'])
on conflict (id) do update
set public = false, file_size_limit = 52428800, allowed_mime_types = array['image/jpeg', 'video/mp4', 'video/webm', 'video/quicktime', 'video/3gpp'];

insert into public.archive_photos (object_name)
select 'kelulusan-smp.jpg'
where exists (
  select 1 from storage.objects
  where bucket_id = 'kenangan' and name = 'kelulusan-smp.jpg'
)
on conflict (object_name) do nothing;

-- Refresh PostgREST schema cache after adding archive tables.
notify pgrst, 'reload schema';
