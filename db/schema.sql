-- db/schema.sql — 마감 판 DB 정의(테이블, 제약, RLS, 정책, 함수, 권한)
-- 만든 방법: 클로드에게 현재 DB 정의를 SQL로 내보내게 함(공고 2.7.2항).
--   Supabase에 적용한 마이그레이션 db/migrations/0001_init.sql, 0002_revoke_rls_auto_enable.sql, 0003_whitespace_and_source.sql을 차례로 합친 것이다.
--   마감 전에 Supabase MCP로 실제 DB와 대조해 차이가 있으면 이 파일을 고친다.
-- 정책(policy): qz_ 테이블에는 RLS를 켜고 정책을 하나도 두지 않는다(모두 거부).
--   anon·authenticated의 테이블 권한도 모두 회수했다. 접근은 security definer 함수로만 한다.

-- 기말 과제: 공정한 온라인 퀴즈 대회 웹 앱 — DB 정의
-- 원칙(docs/DESIGN.md 1절)
--   1) qz_ 테이블은 anon·authenticated에 권한을 주지 않고 RLS를 켠다(정책 없음 = 모두 거부).
--   2) 모든 읽기·쓰기는 security definer 함수로만 하며, 함수 안에서 auth.uid()와 now()로 규칙을 검사한다.
--   3) 함수 실행 권한은 PUBLIC에서 회수하고 필요한 역할에만 준다.
-- 금지한 요청은 '막힘: ...'으로 시작하는 오류(SQLSTATE P0001)로 거부한다.

begin;

-- ───────────────────────── 테이블 ─────────────────────────

create table if not exists public.qz_profiles (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 40),
  role         text check (role in ('setter', 'player')),
  created_at   timestamptz not null default now()
);

create table if not exists public.qz_contests (
  id          uuid primary key default gen_random_uuid(),
  setter_id   uuid not null references public.qz_profiles (user_id) on delete cascade,
  title       text not null check (char_length(btrim(title)) between 1 and 100),
  starts_at   timestamptz not null,
  ends_at     timestamptz not null,
  source_text text not null default '' check (char_length(source_text) <= 50000),
  last_ai_at  timestamptz,
  created_at  timestamptz not null default now(),
  constraint qz_contests_length check (
    ends_at - starts_at >= interval '6 minutes' and ends_at - starts_at <= interval '24 hours'
  )
);

create table if not exists public.qz_questions (
  id              uuid primary key default gen_random_uuid(),
  contest_id      uuid not null references public.qz_contests (id) on delete cascade,
  body            text not null check (char_length(btrim(body)) between 1 and 2000),
  choices         text[] not null check (array_length(choices, 1) = 4 and array_ndims(choices) = 1),
  correct_choice  smallint not null check (correct_choice between 1 and 4),
  approved        boolean not null default false,
  criterion       text not null default '' check (char_length(criterion) <= 1000),
  evidence        text not null default '' check (char_length(evidence) <= 2000),
  evidence_source text not null default '' check (char_length(evidence_source) <= 1000),
  origin          text not null default 'manual' check (origin in ('manual', 'ai')),
  created_at      timestamptz not null default now(),
  approved_at     timestamptz
);
create index if not exists qz_questions_contest_idx on public.qz_questions (contest_id);

create table if not exists public.qz_attempts (
  id             uuid primary key default gen_random_uuid(),
  contest_id     uuid not null references public.qz_contests (id) on delete cascade,
  player_id      uuid not null references public.qz_profiles (user_id) on delete cascade,
  started_at     timestamptz not null default now(),
  submitted_at   timestamptz,
  score          integer check (score >= 0),
  is_late        boolean,
  leave_count    integer not null default 0 check (leave_count >= 0),
  question_order uuid[] not null,
  choice_orders  jsonb not null,
  constraint qz_attempts_once unique (contest_id, player_id)
);

create table if not exists public.qz_responses (
  attempt_id  uuid not null references public.qz_attempts (id) on delete cascade,
  question_id uuid not null references public.qz_questions (id) on delete cascade,
  choice      smallint not null check (choice between 1 and 4),
  primary key (attempt_id, question_id)
);

-- ───────────────────────── 직접 접근 차단 ─────────────────────────

alter table public.qz_profiles  enable row level security;
alter table public.qz_contests  enable row level security;
alter table public.qz_questions enable row level security;
alter table public.qz_attempts  enable row level security;
alter table public.qz_responses enable row level security;

revoke all on table public.qz_profiles, public.qz_contests, public.qz_questions,
  public.qz_attempts, public.qz_responses from public, anon, authenticated;

-- ───────────────────────── 트리거 ─────────────────────────

-- 역할은 한 번 정하면 바꿀 수 없음(2.1), user_id도 바꿀 수 없음
create or replace function public.qz_guard_profile()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.user_id is distinct from old.user_id then
    raise exception '막힘: 사용자 번호는 바꿀 수 없음';
  end if;
  if old.role is not null and new.role is distinct from old.role then
    raise exception '막힘: 역할은 바꿀 수 없음';
  end if;
  return new;
end;
$$;

drop trigger if exists qz_guard_profile on public.qz_profiles;
create trigger qz_guard_profile before update on public.qz_profiles
  for each row execute function public.qz_guard_profile();

-- 제출한 응시의 점수·시각은 바뀌지 않음(2.3-5). 함수도 이 규칙을 지키는지 트리거로 한 번 더 막음
create or replace function public.qz_guard_attempt()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.submitted_at is not null and (
       new.submitted_at is distinct from old.submitted_at
    or new.score is distinct from old.score
    or new.is_late is distinct from old.is_late
    or new.started_at is distinct from old.started_at
    or new.leave_count is distinct from old.leave_count) then
    raise exception '막힘: 제출한 응시는 바꿀 수 없음';
  end if;
  if new.contest_id is distinct from old.contest_id or new.player_id is distinct from old.player_id
     or new.question_order is distinct from old.question_order
     or new.choice_orders is distinct from old.choice_orders then
    raise exception '막힘: 응시 정보는 바꿀 수 없음';
  end if;
  return new;
end;
$$;

drop trigger if exists qz_guard_attempt on public.qz_attempts;
create trigger qz_guard_attempt before update on public.qz_attempts
  for each row execute function public.qz_guard_attempt();

-- 제출한 답안은 바뀌지 않음(2.2-4)
create or replace function public.qz_guard_response()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception '막힘: 제출한 답안은 바꿀 수 없음';
end;
$$;

drop trigger if exists qz_guard_response on public.qz_responses;
create trigger qz_guard_response before update or delete on public.qz_responses
  for each row execute function public.qz_guard_response();

-- 새 사용자의 프로필(역할은 비워 둠). 이름은 깃허브 아이디를 쓰고, 이메일은 쓰지 않음
create or replace function public.qz_default_name(p_meta jsonb, p_id uuid)
returns text
language sql
immutable
set search_path = ''
as $$
  select left(coalesce(
    nullif(btrim(p_meta ->> 'user_name'), ''),
    nullif(btrim(p_meta ->> 'preferred_username'), ''),
    nullif(btrim(p_meta ->> 'name'), ''),
    'user-' || left(p_id::text, 6)
  ), 40);
$$;

create or replace function public.qz_handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.qz_profiles (user_id, display_name)
  values (new.id, public.qz_default_name(new.raw_user_meta_data, new.id))
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists qz_on_auth_user_created on auth.users;
create trigger qz_on_auth_user_created after insert on auth.users
  for each row execute function public.qz_handle_new_user();

-- ───────────────────────── 내부 도우미 ─────────────────────────

-- 로그인한 사용자 번호(없으면 막힘)
create or replace function public.qz_uid()
returns uuid
language plpgsql
stable
set search_path = ''
as $$
declare v uuid := auth.uid();
begin
  if v is null then
    raise exception '막힘: 로그인이 필요함';
  end if;
  return v;
end;
$$;

-- 자기 대회이고 아직 시작 전인지 확인하고 대회 행을 돌려줌(잠금)
create or replace function public.qz_owned_unstarted(p_contest uuid)
returns public.qz_contests
language plpgsql
security definer
set search_path = ''
as $$
declare c public.qz_contests;
begin
  select * into c from public.qz_contests where id = p_contest for update;
  if not found then
    raise exception '막힘: 없는 대회';
  end if;
  if c.setter_id <> public.qz_uid() then
    raise exception '막힘: 자기가 만든 대회만 고칠 수 있음';
  end if;
  if now() >= c.starts_at then
    raise exception '막힘: 시작한 대회는 고칠 수 없음';
  end if;
  return c;
end;
$$;

-- 시각 검사: 시작은 지금 이후(입력이 분 단위이므로 현재 분부터 허용), 길이 6분~24시간
create or replace function public.qz_check_times(p_starts timestamptz, p_ends timestamptz)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if p_starts is null or p_ends is null then
    raise exception '막힘: 시작 시각과 종료 시각을 넣어야 함';
  end if;
  if p_starts < date_trunc('minute', now()) then
    raise exception '막힘: 시작 시각은 지금 이후여야 함';
  end if;
  if p_ends - p_starts < interval '6 minutes' or p_ends - p_starts > interval '24 hours' then
    raise exception '막힘: 대회 길이는 6분 이상 24시간 이하여야 함';
  end if;
end;
$$;

-- 선택지·본문 정규화(비교용): 앞뒤 공백 제거, 공백 묶기, 소문자
create or replace function public.qz_norm(p text)
returns text
language sql
immutable
set search_path = ''
as $$
  select lower(regexp_replace(btrim(coalesce(p, '')), '\s+', ' ', 'g'));
$$;

-- 문항 형식 검사(저장할 때)
create or replace function public.qz_check_question_shape(p_body text, p_choices text[], p_correct int)
returns void
language plpgsql
immutable
set search_path = ''
as $$
declare i int;
begin
  if p_body is null or btrim(p_body) = '' then
    raise exception '막힘: 본문을 넣어야 함';
  end if;
  if p_choices is null or array_ndims(p_choices) <> 1 or array_length(p_choices, 1) <> 4 then
    raise exception '막힘: 선택지는 4개여야 함';
  end if;
  for i in 1..4 loop
    if p_choices[i] is null or btrim(p_choices[i]) = '' then
      raise exception '막힘: 빈 선택지가 있음';
    end if;
  end loop;
  if p_correct is null or p_correct not between 1 and 4 then
    raise exception '막힘: 정답은 1~4 가운데 하나여야 함';
  end if;
end;
$$;

-- ───────────────────────── 누구나 부르는 함수 ─────────────────────────

-- 대회 목록: 시작 전·진행 중·끝난 대회 모두, 개수 제한 없음(2.6.1, 12/04 보완)
create or replace function public.qz_list_contests()
returns table (id uuid, title text, starts_at timestamptz, ends_at timestamptz,
               setter_name text, approved_count int, server_now timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.title, c.starts_at, c.ends_at, p.display_name,
         (select count(*)::int from public.qz_questions q where q.contest_id = c.id and q.approved),
         now()
  from public.qz_contests c
  join public.qz_profiles p on p.user_id = c.setter_id
  order by c.starts_at desc, c.created_at desc;
$$;

-- 대회 정보(문항·정답 없음). 자료는 출제자 본인에게만
create or replace function public.qz_get_contest(p_contest uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', c.id,
    'title', c.title,
    'starts_at', c.starts_at,
    'ends_at', c.ends_at,
    'reveal_at', c.ends_at + interval '5 minutes',
    'setter_name', p.display_name,
    'is_owner', coalesce(c.setter_id = auth.uid(), false),
    'approved_count', (select count(*) from public.qz_questions q where q.contest_id = c.id and q.approved),
    'source_text', case when c.setter_id = auth.uid() then c.source_text end,
    'server_now', now()
  )
  from public.qz_contests c
  join public.qz_profiles p on p.user_id = c.setter_id
  where c.id = p_contest;
$$;

-- 순위표: 제한 시간 안 제출만, 같은 점수·같은 초는 같은 순위, 다음 순위는 건너뜀(2.3-4)
create or replace function public.qz_leaderboard(p_contest uuid)
returns table (rank int, display_name text, score int, elapsed int)
language sql
stable
security definer
set search_path = ''
as $$
  with done as (
    select p.display_name, a.score,
           floor(extract(epoch from (a.submitted_at - a.started_at)))::int as elapsed,
           a.submitted_at
    from public.qz_attempts a
    join public.qz_profiles p on p.user_id = a.player_id
    where a.contest_id = p_contest
      and a.submitted_at is not null
      and a.is_late = false
  )
  select (rank() over (order by d.score desc, d.elapsed asc))::int, d.display_name, d.score, d.elapsed
  from done d
  order by 1, d.submitted_at;
$$;

-- ───────────────────────── 로그인한 사용자 ─────────────────────────

-- 내 프로필(없으면 만듦)
create or replace function public.qz_me()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := public.qz_uid();
  v public.qz_profiles;
begin
  select * into v from public.qz_profiles where user_id = v_uid;
  if not found then
    insert into public.qz_profiles (user_id, display_name)
    select u.id, public.qz_default_name(u.raw_user_meta_data, u.id)
    from auth.users u where u.id = v_uid
    on conflict (user_id) do nothing;
    select * into v from public.qz_profiles where user_id = v_uid;
  end if;
  return jsonb_build_object('user_id', v.user_id, 'display_name', v.display_name, 'role', v.role);
end;
$$;

-- 역할 고르기: 역할이 비어 있을 때 한 번만(2.1)
create or replace function public.qz_choose_role(p_role text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_uid uuid := public.qz_uid();
begin
  perform public.qz_me();
  if p_role not in ('setter', 'player') then
    raise exception '막힘: 역할은 setter 또는 player';
  end if;
  update public.qz_profiles set role = p_role where user_id = v_uid and role is null;
  if not found then
    raise exception '막힘: 역할은 이미 정해져 바꿀 수 없음';
  end if;
  return public.qz_me();
end;
$$;

-- 대회 개최: 출제자만(2.2-1), 시각 규칙(2.2-3)
create or replace function public.qz_create_contest(p_title text, p_starts timestamptz, p_ends timestamptz,
                                                    p_source text default '')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := public.qz_uid();
  v_id uuid;
begin
  if not exists (select 1 from public.qz_profiles where user_id = v_uid and role = 'setter') then
    raise exception '막힘: 출제자만 대회를 개최할 수 있음';
  end if;
  if p_title is null or btrim(p_title) = '' then
    raise exception '막힘: 대회 이름을 넣어야 함';
  end if;
  perform public.qz_check_times(p_starts, p_ends);
  insert into public.qz_contests (setter_id, title, starts_at, ends_at, source_text)
  values (v_uid, btrim(p_title), p_starts, p_ends, coalesce(p_source, ''))
  returning id into v_id;
  return v_id;
end;
$$;

-- 대회 수정: 자기 대회, 시작 전(2.2-3)
create or replace function public.qz_update_contest(p_contest uuid, p_title text, p_starts timestamptz,
                                                    p_ends timestamptz)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.qz_owned_unstarted(p_contest);
  if p_title is null or btrim(p_title) = '' then
    raise exception '막힘: 대회 이름을 넣어야 함';
  end if;
  perform public.qz_check_times(p_starts, p_ends);
  update public.qz_contests
     set title = btrim(p_title), starts_at = p_starts, ends_at = p_ends
   where id = p_contest;
end;
$$;

-- 자료 저장: 자기 대회, 시작 전
create or replace function public.qz_save_source(p_contest uuid, p_source text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.qz_owned_unstarted(p_contest);
  update public.qz_contests set source_text = coalesce(p_source, '') where id = p_contest;
end;
$$;

-- 문항 넣기(초안): 자기 대회, 시작 전(2.2-1, 2.2-2)
create or replace function public.qz_add_question(
  p_contest uuid, p_body text, p_choices text[], p_correct int,
  p_criterion text default '', p_evidence text default '', p_evidence_source text default '',
  p_origin text default 'manual')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare v_id uuid;
begin
  perform public.qz_owned_unstarted(p_contest);
  perform public.qz_check_question_shape(p_body, p_choices, p_correct);
  if (select count(*) from public.qz_questions where contest_id = p_contest) >= 100 then
    raise exception '막힘: 한 대회의 문항은 100개까지';
  end if;
  insert into public.qz_questions (contest_id, body, choices, correct_choice, approved,
                                   criterion, evidence, evidence_source, origin)
  values (p_contest, btrim(p_body), array[btrim(p_choices[1]), btrim(p_choices[2]),
          btrim(p_choices[3]), btrim(p_choices[4])], p_correct, false,
          btrim(coalesce(p_criterion, '')), btrim(coalesce(p_evidence, '')),
          btrim(coalesce(p_evidence_source, '')),
          case when p_origin = 'ai' then 'ai' else 'manual' end)
  returning id into v_id;
  return v_id;
end;
$$;

-- 문항 수정: 자기 대회, 시작 전. 고치면 다시 초안(승인 뒤 고쳐 승인 조건을 피하는 것을 막음)
create or replace function public.qz_update_question(
  p_question uuid, p_body text, p_choices text[], p_correct int,
  p_criterion text, p_evidence text, p_evidence_source text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_contest uuid;
begin
  select contest_id into v_contest from public.qz_questions where id = p_question;
  if v_contest is null then
    raise exception '막힘: 없는 문항';
  end if;
  perform public.qz_owned_unstarted(v_contest);
  perform public.qz_check_question_shape(p_body, p_choices, p_correct);
  update public.qz_questions
     set body = btrim(p_body),
         choices = array[btrim(p_choices[1]), btrim(p_choices[2]), btrim(p_choices[3]), btrim(p_choices[4])],
         correct_choice = p_correct,
         criterion = btrim(coalesce(p_criterion, '')),
         evidence = btrim(coalesce(p_evidence, '')),
         evidence_source = btrim(coalesce(p_evidence_source, '')),
         approved = false,
         approved_at = null
   where id = p_question;
end;
$$;

create or replace function public.qz_delete_question(p_question uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_contest uuid;
begin
  select contest_id into v_contest from public.qz_questions where id = p_question;
  if v_contest is null then
    raise exception '막힘: 없는 문항';
  end if;
  perform public.qz_owned_unstarted(v_contest);
  delete from public.qz_questions where id = p_question;
end;
$$;

-- 승인: 자기 대회, 시작 전, 2.5-3의 4가지 조건
create or replace function public.qz_approve_question(p_question uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  q public.qz_questions;
  c public.qz_contests;
  v_norm_source text;
  v_norm_evidence text;
begin
  select * into q from public.qz_questions where id = p_question for update;
  if not found then
    raise exception '막힘: 없는 문항';
  end if;
  c := public.qz_owned_unstarted(q.contest_id);
  if q.approved then
    raise exception '막힘: 이미 승인한 문항';
  end if;

  -- ① 최상급 표현이 있으면 판단 기준 필수(본문과 선택지 모두 봄)
  if (q.body || ' ' || array_to_string(q.choices, ' ')) ~ '(가장|최초|최고|제일|최대|최소)'
     and btrim(q.criterion) = '' then
    raise exception '막힘: 최상급 표현이 있어 판단 기준을 적어야 함';
  end if;

  -- ② 근거 문장은 대회 자료에 그대로 있어야 함(공백 묶음만 같게 봄)
  v_norm_evidence := regexp_replace(btrim(q.evidence), '\s+', ' ', 'g');
  v_norm_source := regexp_replace(c.source_text, '\s+', ' ', 'g');
  if char_length(v_norm_evidence) < 5 then
    raise exception '막힘: 근거 문장을 자료에서 그대로 따와 넣어야 함';
  end if;
  if strpos(v_norm_source, v_norm_evidence) = 0 then
    raise exception '막힘: 근거 문장이 대회 자료에 없음';
  end if;

  -- ③ 근거의 출처 필수
  if btrim(q.evidence_source) = '' then
    raise exception '막힘: 근거의 출처를 적어야 함';
  end if;

  -- ④ 선택지 4개가 서로 다름
  if (select count(distinct public.qz_norm(x)) from unnest(q.choices) x) <> 4 then
    raise exception '막힘: 선택지 4개가 서로 달라야 함';
  end if;

  update public.qz_questions set approved = true, approved_at = now() where id = p_question;
end;
$$;

create or replace function public.qz_unapprove_question(p_question uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_contest uuid;
begin
  select contest_id into v_contest from public.qz_questions where id = p_question;
  if v_contest is null then
    raise exception '막힘: 없는 문항';
  end if;
  perform public.qz_owned_unstarted(v_contest);
  update public.qz_questions set approved = false, approved_at = null where id = p_question;
end;
$$;

-- 출제자: 자기 대회의 문항 전체(정답 포함)
create or replace function public.qz_setter_questions(p_contest uuid)
returns table (id uuid, body text, choices text[], correct_choice int, approved boolean,
               criterion text, evidence text, evidence_source text, origin text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.qz_contests c where c.id = p_contest and c.setter_id = public.qz_uid()) then
    raise exception '막힘: 자기가 만든 대회만 볼 수 있음';
  end if;
  return query
    select q.id, q.body, q.choices, q.correct_choice::int, q.approved, q.criterion, q.evidence,
           q.evidence_source, q.origin, q.created_at
    from public.qz_questions q
    where q.contest_id = p_contest
    order by q.created_at, q.id;
end;
$$;

-- 출제자: 응시 목록과 화면 이탈 횟수(2.2-8)
create or replace function public.qz_attempt_list(p_contest uuid)
returns table (attempt_id uuid, display_name text, started_at timestamptz, submitted_at timestamptz,
               is_late boolean, score int, elapsed int, leave_count int)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.qz_contests c where c.id = p_contest and c.setter_id = public.qz_uid()) then
    raise exception '막힘: 자기가 만든 대회만 볼 수 있음';
  end if;
  return query
    select a.id, p.display_name, a.started_at, a.submitted_at, a.is_late, a.score,
           case when a.submitted_at is null then null
                else floor(extract(epoch from (a.submitted_at - a.started_at)))::int end,
           a.leave_count
    from public.qz_attempts a
    join public.qz_profiles p on p.user_id = a.player_id
    where a.contest_id = p_contest
    order by a.started_at;
end;
$$;

-- AI 초안 호출 허가: 자기 대회, 시작 전, 10초 간격. 자료를 돌려줌
create or replace function public.qz_ai_allowed(p_contest uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare c public.qz_contests;
begin
  c := public.qz_owned_unstarted(p_contest);
  if c.last_ai_at is not null and now() - c.last_ai_at < interval '10 seconds' then
    raise exception '막힘: AI 초안은 10초에 한 번만 만들 수 있음';
  end if;
  if btrim(c.source_text) = '' then
    raise exception '막힘: 먼저 자료를 저장해야 함';
  end if;
  update public.qz_contests set last_ai_at = now() where id = p_contest;
  return c.source_text;
end;
$$;

-- ───────────────────────── 응시 ─────────────────────────

-- 응시 시작: 응시자, 진행 중, 승인 문항 5~20개, 1회(2.1, 2.2-3, 2.2-4), 순서 섞기(2.2-7)
create or replace function public.qz_start_attempt(p_contest uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := public.qz_uid();
  c public.qz_contests;
  v_n int;
  v_order uuid[];
  v_orders jsonb;
  v_id uuid;
begin
  if not exists (select 1 from public.qz_profiles where user_id = v_uid and role = 'player') then
    raise exception '막힘: 응시자만 응시할 수 있음';
  end if;
  select * into c from public.qz_contests where id = p_contest;
  if not found then
    raise exception '막힘: 없는 대회';
  end if;
  if c.setter_id = v_uid then
    raise exception '막힘: 자기가 만든 대회에는 응시할 수 없음';
  end if;
  if now() < c.starts_at then
    raise exception '막힘: 아직 시작하지 않은 대회';
  end if;
  if now() >= c.ends_at then
    raise exception '막힘: 끝난 대회';
  end if;
  if exists (select 1 from public.qz_attempts where contest_id = p_contest and player_id = v_uid) then
    raise exception '막힘: 이미 응시한 대회(한 번만 응시할 수 있음)';
  end if;

  select count(*) into v_n from public.qz_questions where contest_id = p_contest and approved;
  if v_n < 5 or v_n > 20 then
    raise exception '막힘: 승인한 문항이 5개 이상 20개 이하일 때만 응시할 수 있음(지금 %개)', v_n;
  end if;

  select array_agg(q.id order by random()),
         jsonb_object_agg(q.id::text, (select jsonb_agg(k order by random()) from generate_series(1, 4) k))
    into v_order, v_orders
  from public.qz_questions q
  where q.contest_id = p_contest and q.approved;

  begin
    insert into public.qz_attempts (contest_id, player_id, question_order, choice_orders)
    values (p_contest, v_uid, v_order, v_orders)
    returning id into v_id;
  exception when unique_violation then
    raise exception '막힘: 이미 응시한 대회(한 번만 응시할 수 있음)';
  end;
  return v_id;
end;
$$;

-- 내 응시(대회 기준): 섞은 순서의 문항과 선택지. 정답은 없음.
-- 제한 시간이 지나도 제출 전이면 문항을 그대로 돌려줌(12/04 보완)
create or replace function public.qz_get_attempt(p_contest uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := public.qz_uid();
  a public.qz_attempts;
  v_questions jsonb;
begin
  select * into a from public.qz_attempts where contest_id = p_contest and player_id = v_uid;
  if not found then
    return null;
  end if;

  select jsonb_agg(jsonb_build_object(
           'id', q.id,
           'body', q.body,
           'choices', (select jsonb_agg(jsonb_build_object('n', k.n_txt::int, 'text', q.choices[k.n_txt::int])
                                  order by k.ord)
                       from jsonb_array_elements_text(a.choice_orders -> q.id::text)
                            with ordinality as k(n_txt, ord))
         ) order by o.ord)
    into v_questions
  from unnest(a.question_order) with ordinality as o(qid, ord)
  join public.qz_questions q on q.id = o.qid;

  return jsonb_build_object(
    'attempt_id', a.id,
    'started_at', a.started_at,
    'deadline', a.started_at + interval '5 minutes',
    'submitted_at', a.submitted_at,
    'is_late', a.is_late,
    'score', a.score,
    'leave_count', a.leave_count,
    'server_now', now(),
    'questions', coalesce(v_questions, '[]'::jsonb)
  );
end;
$$;

-- 제출: 1회, 서버 시각으로 지각 판정, 점수는 DB가 계산(2.2-4, 2.2-5, 2.2-6)
-- p_answers: {"문항 id": 원래 선택지 번호(1~4)}. 응시에 없는 문항과 1~4 밖의 값은 무시
create or replace function public.qz_submit(p_attempt uuid, p_answers jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := public.qz_uid();
  a public.qz_attempts;
  v_now timestamptz := now();
  v_late boolean;
  v_score int;
begin
  select * into a from public.qz_attempts where id = p_attempt for update;
  if not found or a.player_id <> v_uid then
    raise exception '막힘: 자기 응시만 제출할 수 있음';
  end if;
  if a.submitted_at is not null then
    raise exception '막힘: 이미 제출함(제출한 답안은 고칠 수 없음)';
  end if;

  v_late := v_now > a.started_at + interval '5 minutes';

  if p_answers is not null and jsonb_typeof(p_answers) = 'object' then
    insert into public.qz_responses (attempt_id, question_id, choice)
    select a.id, e.key::uuid, (e.value #>> '{}')::smallint
    from jsonb_each(p_answers) e
    where e.key ~ '^[0-9a-fA-F-]{36}$'
      and e.key::uuid = any (a.question_order)
      and jsonb_typeof(e.value) in ('number', 'string')
      and (e.value #>> '{}') ~ '^[1-4]$';
  end if;

  if v_late then
    v_score := 0;
  else
    select count(*) into v_score
    from public.qz_responses r
    join public.qz_questions q on q.id = r.question_id
    where r.attempt_id = a.id and r.choice = q.correct_choice;
  end if;

  update public.qz_attempts
     set submitted_at = v_now, is_late = v_late, score = v_score
   where id = a.id;

  return jsonb_build_object(
    'status', case when v_late then 'late' else 'submitted' end,
    'score', v_score,
    'elapsed', floor(extract(epoch from (v_now - a.started_at)))::int
  );
end;
$$;

-- 화면 이탈 기록: 자기 응시, 제출 전(2.2-8)
create or replace function public.qz_record_leave(p_attempt uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare v_count int;
begin
  update public.qz_attempts
     set leave_count = leave_count + 1
   where id = p_attempt and player_id = public.qz_uid() and submitted_at is null
  returning leave_count into v_count;
  if v_count is null then
    raise exception '막힘: 제출 전의 자기 응시만 기록할 수 있음';
  end if;
  return v_count;
end;
$$;

-- 내 답안: 자기 응시만. 정답·맞고 틀림은 공개 시각(종료+5분) 뒤에만(2.3-1~3)
create or replace function public.qz_my_answers(p_contest uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := public.qz_uid();
  a public.qz_attempts;
  c public.qz_contests;
  v_reveal boolean;
  v_rows jsonb;
begin
  select * into a from public.qz_attempts where contest_id = p_contest and player_id = v_uid;
  if not found or a.submitted_at is null then
    return null;
  end if;
  select * into c from public.qz_contests where id = p_contest;
  v_reveal := now() >= c.ends_at + interval '5 minutes';

  select jsonb_agg(
           jsonb_build_object(
             'body', q.body,
             'my_choice', case when r.choice is null then null else q.choices[r.choice] end
           )
           || case when v_reveal then jsonb_build_object(
                'correct_choice', q.choices[q.correct_choice],
                'is_correct', coalesce(r.choice = q.correct_choice, false))
              else '{}'::jsonb end
           order by o.ord)
    into v_rows
  from unnest(a.question_order) with ordinality as o(qid, ord)
  join public.qz_questions q on q.id = o.qid
  left join public.qz_responses r on r.attempt_id = a.id and r.question_id = q.id;

  return jsonb_build_object(
    'score', a.score,
    'is_late', a.is_late,
    'elapsed', floor(extract(epoch from (a.submitted_at - a.started_at)))::int,
    'reveal', v_reveal,
    'reveal_at', c.ends_at + interval '5 minutes',
    'rows', coalesce(v_rows, '[]'::jsonb)
  );
end;
$$;

-- ───────────────────────── 실행 권한 ─────────────────────────

do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname like 'qz\_%'
  loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
  end loop;
end;
$$;

grant execute on function public.qz_list_contests()         to anon, authenticated;
grant execute on function public.qz_get_contest(uuid)       to anon, authenticated;
grant execute on function public.qz_leaderboard(uuid)       to anon, authenticated;

grant execute on function public.qz_me()                                          to authenticated;
grant execute on function public.qz_choose_role(text)                             to authenticated;
grant execute on function public.qz_create_contest(text, timestamptz, timestamptz, text) to authenticated;
grant execute on function public.qz_update_contest(uuid, text, timestamptz, timestamptz) to authenticated;
grant execute on function public.qz_save_source(uuid, text)                       to authenticated;
grant execute on function public.qz_add_question(uuid, text, text[], int, text, text, text, text) to authenticated;
grant execute on function public.qz_update_question(uuid, text, text[], int, text, text, text) to authenticated;
grant execute on function public.qz_delete_question(uuid)                         to authenticated;
grant execute on function public.qz_approve_question(uuid)                        to authenticated;
grant execute on function public.qz_unapprove_question(uuid)                      to authenticated;
grant execute on function public.qz_setter_questions(uuid)                        to authenticated;
grant execute on function public.qz_attempt_list(uuid)                            to authenticated;
grant execute on function public.qz_ai_allowed(uuid)                              to authenticated;
grant execute on function public.qz_start_attempt(uuid)                           to authenticated;
grant execute on function public.qz_get_attempt(uuid)                             to authenticated;
grant execute on function public.qz_submit(uuid, jsonb)                           to authenticated;
grant execute on function public.qz_record_leave(uuid)                            to authenticated;
grant execute on function public.qz_my_answers(uuid)                              to authenticated;

commit;


-- ───────────────────────── 0002 ─────────────────────────
-- 0002: Supabase가 자동으로 만든 이벤트 트리거 함수 rls_auto_enable()의 외부 실행 권한 회수
-- 발견: Supabase MCP get_advisors(security) — anon_security_definer_function_executable
--   public.rls_auto_enable()이 security definer인데 anon·authenticated가 /rest/v1/rpc/rls_auto_enable 로 실행 가능했음
--   (프로젝트를 만들 때 「Enable RLS on new tables automatically」를 켜서 생긴 함수. 앱 코드가 만든 것이 아님)
-- 조치: 실행 권한만 회수. 이벤트 트리거 ensure_rls는 그대로 동작함(확인: evtenabled = O)
-- 적용: 2026-12-08 Supabase MCP apply_migration
-- 빈 DB(시험용 DB 등)에는 이 함수가 없으므로, 있을 때만 회수함(2026-12-09 rules-reviewer 지적 3번)
do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end $$;


-- ───────────────────────── 0003 ─────────────────────────
-- 0003: 공백 문자로 승인 조건(공고 2.5절 3번)을 피하는 허점과, 승인 뒤 자료를 바꾸는 허점을 막음
-- 발견: 2026-12-09 rules-reviewer 서브에이전트 지적 1번(높음)·2번(중간)
--   btrim()은 보통 공백(' ')만 지워서 줄바꿈·탭·전각 공백(U+3000)이 남았음
--   ① 선택지 '서울'과 E'서울\n'을 다른 선택지로 봄 ② 근거의 출처·판단 기준이 줄바꿈이나 탭뿐이어도 채운 것으로 봄
--   ③ 승인한 뒤 자료를 바꾸면 근거 문장이 자료에 없는 승인 문항이 남음
-- 재현: tests/sql/10_rules.sql의 H9·H10(커밋 b29f72a에서 7건 실패)
begin;

-- 앞뒤의 모든 공백 문자(줄바꿈, 탭, 줄 없는 공백 U+00A0, 전각 공백 U+3000, 폭 없는 공백 U+200B·U+FEFF)를 지움
create or replace function public.qz_trim(p text)
returns text
language sql
immutable
set search_path = ''
as $$
  -- 공백 문자 묶음: [\s U+00A0 U+3000 U+200B U+FEFF]
  select regexp_replace(coalesce(p, ''),
    '^' || ('[\s' || chr(160) || chr(12288) || chr(8203) || chr(65279) || ']') || '+|' || ('[\s' || chr(160) || chr(12288) || chr(8203) || chr(65279) || ']') || '+$', '', 'g');
$$;

-- 비교용 정규화: 앞뒤 공백 문자 제거, 안쪽 공백 문자 묶기, 소문자
create or replace function public.qz_norm(p text)
returns text
language sql
immutable
set search_path = ''
as $$
  select lower(regexp_replace(public.qz_trim(p), ('[\s' || chr(160) || chr(12288) || chr(8203) || chr(65279) || ']') || '+', ' ', 'g'));
$$;

-- 자료 속 근거 문장 찾기용 정규화(대소문자는 그대로)
create or replace function public.qz_space(p text)
returns text
language sql
immutable
set search_path = ''
as $$
  select regexp_replace(public.qz_trim(p), ('[\s' || chr(160) || chr(12288) || chr(8203) || chr(65279) || ']') || '+', ' ', 'g');
$$;

create or replace function public.qz_check_question_shape(p_body text, p_choices text[], p_correct int)
returns void
language plpgsql
immutable
set search_path = ''
as $$
declare i int;
begin
  if public.qz_trim(p_body) = '' then
    raise exception '막힘: 본문을 넣어야 함';
  end if;
  if p_choices is null or array_ndims(p_choices) <> 1 or array_length(p_choices, 1) <> 4 then
    raise exception '막힘: 선택지는 4개여야 함';
  end if;
  for i in 1..4 loop
    if public.qz_trim(p_choices[i]) = '' then
      raise exception '막힘: 빈 선택지가 있음';
    end if;
    if char_length(p_choices[i]) > 500 then
      raise exception '막힘: 선택지는 500자까지';
    end if;
  end loop;
  if p_correct is null or p_correct not between 1 and 4 then
    raise exception '막힘: 정답은 1~4 가운데 하나여야 함';
  end if;
end;
$$;

-- 자료 저장: 자기 대회, 시작 전. 바꾼 자료에 근거 문장이 없는 승인 문항은 승인을 풂
create or replace function public.qz_save_source(p_contest uuid, p_source text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_src text;
begin
  perform public.qz_owned_unstarted(p_contest);
  update public.qz_contests set source_text = coalesce(p_source, '') where id = p_contest;
  v_src := public.qz_space(coalesce(p_source, ''));
  update public.qz_questions
     set approved = false, approved_at = null
   where contest_id = p_contest
     and approved
     and strpos(v_src, public.qz_space(evidence)) = 0;
end;
$$;

create or replace function public.qz_add_question(
  p_contest uuid, p_body text, p_choices text[], p_correct int,
  p_criterion text default '', p_evidence text default '', p_evidence_source text default '',
  p_origin text default 'manual')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare v_id uuid;
begin
  perform public.qz_owned_unstarted(p_contest);
  perform public.qz_check_question_shape(p_body, p_choices, p_correct);
  if (select count(*) from public.qz_questions where contest_id = p_contest) >= 100 then
    raise exception '막힘: 한 대회의 문항은 100개까지';
  end if;
  insert into public.qz_questions (contest_id, body, choices, correct_choice, approved,
                                   criterion, evidence, evidence_source, origin)
  values (p_contest, public.qz_trim(p_body),
          array[public.qz_trim(p_choices[1]), public.qz_trim(p_choices[2]),
                public.qz_trim(p_choices[3]), public.qz_trim(p_choices[4])],
          p_correct, false,
          public.qz_trim(p_criterion), public.qz_trim(p_evidence), public.qz_trim(p_evidence_source),
          case when p_origin = 'ai' then 'ai' else 'manual' end)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.qz_update_question(
  p_question uuid, p_body text, p_choices text[], p_correct int,
  p_criterion text, p_evidence text, p_evidence_source text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_contest uuid;
begin
  select contest_id into v_contest from public.qz_questions where id = p_question;
  if v_contest is null then
    raise exception '막힘: 없는 문항';
  end if;
  perform public.qz_owned_unstarted(v_contest);
  perform public.qz_check_question_shape(p_body, p_choices, p_correct);
  update public.qz_questions
     set body = public.qz_trim(p_body),
         choices = array[public.qz_trim(p_choices[1]), public.qz_trim(p_choices[2]),
                         public.qz_trim(p_choices[3]), public.qz_trim(p_choices[4])],
         correct_choice = p_correct,
         criterion = public.qz_trim(p_criterion),
         evidence = public.qz_trim(p_evidence),
         evidence_source = public.qz_trim(p_evidence_source),
         approved = false,
         approved_at = null
   where id = p_question;
end;
$$;

-- 승인: 자기 대회, 시작 전, 2.5-3의 4가지 조건(빈칸 판정과 비교는 모든 공백 문자를 지우고 함)
create or replace function public.qz_approve_question(p_question uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  q public.qz_questions;
  c public.qz_contests;
  v_norm_evidence text;
begin
  select * into q from public.qz_questions where id = p_question for update;
  if not found then
    raise exception '막힘: 없는 문항';
  end if;
  c := public.qz_owned_unstarted(q.contest_id);
  if q.approved then
    raise exception '막힘: 이미 승인한 문항';
  end if;

  -- ① 최상급 표현이 있으면 판단 기준 필수(본문과 선택지 모두 봄)
  if (q.body || ' ' || array_to_string(q.choices, ' ')) ~ '(가장|최초|최고|제일|최대|최소)'
     and public.qz_trim(q.criterion) = '' then
    raise exception '막힘: 최상급 표현이 있어 판단 기준을 적어야 함';
  end if;

  -- ② 근거 문장은 대회 자료에 그대로 있어야 함(공백 문자 묶음만 같게 봄)
  v_norm_evidence := public.qz_space(q.evidence);
  if char_length(v_norm_evidence) < 5 then
    raise exception '막힘: 근거 문장을 자료에서 그대로 따와 넣어야 함';
  end if;
  if strpos(public.qz_space(c.source_text), v_norm_evidence) = 0 then
    raise exception '막힘: 근거 문장이 대회 자료에 없음';
  end if;

  -- ③ 근거의 출처 필수
  if public.qz_trim(q.evidence_source) = '' then
    raise exception '막힘: 근거의 출처를 적어야 함';
  end if;

  -- ④ 선택지 4개가 서로 다름
  if (select count(distinct public.qz_norm(x)) from unnest(q.choices) x) <> 4 then
    raise exception '막힘: 선택지 4개가 서로 달라야 함';
  end if;

  update public.qz_questions set approved = true, approved_at = now() where id = p_question;
end;
$$;

-- 새 도우미 함수는 외부에서 부르지 못하게 함(기존 함수는 create or replace라 권한이 그대로임)
revoke execute on function public.qz_trim(text) from public, anon, authenticated;
revoke execute on function public.qz_space(text) from public, anon, authenticated;

commit;
