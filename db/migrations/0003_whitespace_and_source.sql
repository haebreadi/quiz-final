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
