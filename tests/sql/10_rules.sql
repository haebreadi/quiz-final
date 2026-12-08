-- 규칙·허점 시험(docs/TEST-PLAN.md의 R·H 항목). run.sh가 마이그레이션 뒤에 실행함
-- 사용자: s1·s2 출제자, p1·p2·p3 응시자, n 역할 없음
\set ON_ERROR_STOP 1
\pset pager off
\o /dev/null

-- ───────── 시험 도구 ─────────
create schema test;
create table test.results (n serial, label text, pass boolean, detail text);
create table test.ids (k text primary key, v uuid);
grant usage on schema test to anon, authenticated;
grant all on all tables in schema test to anon, authenticated;
grant all on all sequences in schema test to anon, authenticated;

create function test.login(p uuid) returns void language sql as $$
  select set_config('request.jwt.claims', case when p is null then '' else json_build_object('sub', p)::text end, false);
$$;
create function test.id(p text) returns uuid language sql stable as $$ select v from test.ids where k = p $$;
create function test.check(p_label text, p_cond boolean, p_detail text default '') returns void language sql as $$
  insert into test.results (label, pass, detail) values (p_label, coalesce(p_cond, false), p_detail);
$$;
-- 막혀야 하는 요청: '막힘'으로 시작하는 오류나 권한 오류(42501)면 통과
create function test.blocked(p_label text, p_sql text) returns void language plpgsql as $$
begin
  execute p_sql;
  insert into test.results (label, pass, detail) values (p_label, false, '막히지 않음');
exception when others then
  insert into test.results (label, pass, detail)
  values (p_label, sqlerrm like '막힘%' or sqlstate = '42501', sqlstate || ' ' || sqlerrm);
end $$;
create function test.ok(p_label text, p_sql text) returns void language plpgsql as $$
begin
  execute p_sql;
  insert into test.results (label, pass, detail) values (p_label, true, '');
exception when others then
  insert into test.results (label, pass, detail) values (p_label, false, sqlstate || ' ' || sqlerrm);
end $$;
grant execute on all functions in schema test to anon, authenticated;

-- ───────── 사용자 ─────────
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'haewoong150+setter1@gmail.com', '{}'),
  ('00000000-0000-0000-0000-0000000000a2', 'haewoong150+setter2@gmail.com', '{}'),
  ('00000000-0000-0000-0000-0000000000b1', 'haewoong150+player1@gmail.com', '{}'),
  ('00000000-0000-0000-0000-0000000000b2', 'haewoong150+player2@gmail.com', '{}'),
  ('00000000-0000-0000-0000-0000000000b3', 'haewoong150+player3@gmail.com', '{}'),
  ('00000000-0000-0000-0000-0000000000c1', 'gh@example.com', '{"user_name":"octo-gh","name":"Octo"}');
insert into test.ids values
  ('s1','00000000-0000-0000-0000-0000000000a1'), ('s2','00000000-0000-0000-0000-0000000000a2'),
  ('p1','00000000-0000-0000-0000-0000000000b1'), ('p2','00000000-0000-0000-0000-0000000000b2'),
  ('p3','00000000-0000-0000-0000-0000000000b3'), ('n','00000000-0000-0000-0000-0000000000c1');
-- 채점용 계정처럼 DB에서 역할·이름을 정함(db/seed-grading-accounts.sql과 같은 방식)
update public.qz_profiles set role = 'setter', display_name = '출제자1' where user_id = test.id('s1');
update public.qz_profiles set role = 'setter', display_name = '출제자2' where user_id = test.id('s2');
update public.qz_profiles set role = 'player', display_name = '응시자1' where user_id = test.id('p1');
update public.qz_profiles set role = 'player', display_name = '응시자2' where user_id = test.id('p2');
update public.qz_profiles set role = 'player', display_name = '응시자3' where user_id = test.id('p3');

select test.check('트리거: 새 사용자 프로필 이름은 깃허브 아이디(이메일 아님)',
  (select display_name from public.qz_profiles where user_id = test.id('n')) = 'octo-gh');
select test.blocked('R1 DB 관리자라도 정한 역할은 바꿀 수 없음(트리거)',
  $q$ update public.qz_profiles set role = 'setter' where user_id = test.id('p1') $q$);

-- 자료와 문항 만들기 도우미(시험 준비용, postgres로 직접 넣음)
create function test.make_contest(p_key text, p_setter text, p_start interval, p_len interval,
                                  p_approved int, p_drafts int default 0) returns uuid
language plpgsql as $$
declare v uuid; i int;
begin
  insert into public.qz_contests (setter_id, title, starts_at, ends_at, source_text)
  values (test.id(p_setter), p_key, now() + p_start, now() + p_start + p_len,
          '서울은 대한민국의 수도이다. 한강은 서울을 가로지른다. 남산의 높이는 약 270미터이다.')
  returning id into v;
  for i in 1..p_approved + p_drafts loop
    insert into public.qz_questions (contest_id, body, choices, correct_choice, approved,
                                     evidence, evidence_source)
    values (v, p_key || ' 문항 ' || i, array['가' || i, '나' || i, '다' || i, '라' || i], 1 + (i % 4),
            i <= p_approved, '서울은 대한민국의 수도이다.', '시험 자료');
  end loop;
  insert into test.ids values (p_key, v);
  return v;
end $$;

select test.make_contest('C_RUN', 's1', interval '-1 minute', interval '30 minutes', 6, 1);
select test.make_contest('C_FEW', 's1', interval '-1 minute', interval '30 minutes', 4);
select test.make_contest('C_MANY', 's1', interval '-1 minute', interval '30 minutes', 21);
select test.make_contest('C_ENDED', 's1', interval '-2 hours', interval '1 hour', 6);
select test.make_contest('C_SOON', 's1', interval '10 minutes', interval '30 minutes', 6);
select test.make_contest('C_REVEAL', 's1', interval '-60 minutes', interval '50 minutes', 5);
select test.make_contest('C_TIE', 's2', interval '-60 minutes', interval '30 minutes', 5);

-- ───────── 외부인(anon) ─────────
set role anon;
select test.login(null);
select test.blocked('H1 외부인: qz_questions 직접 읽기', 'select * from public.qz_questions');
select test.blocked('H1 외부인: qz_attempts 직접 읽기', 'select * from public.qz_attempts');
select test.blocked('H1 외부인: qz_profiles 직접 읽기', 'select * from public.qz_profiles');
select test.blocked('H5 외부인: qz_me 실행', 'select public.qz_me()');
select test.blocked('H5 외부인: qz_setter_questions 실행', format('select * from public.qz_setter_questions(%L)', test.id('C_RUN')));
select test.blocked('H5 외부인: 대회 개최', $q$ select public.qz_create_contest('x', now() + interval '1 hour', now() + interval '2 hours') $q$);
select test.ok('B6 외부인: 대회 목록', 'select * from public.qz_list_contests()');
select test.check('F5 대회 목록: 시작 전·진행 중·끝난 대회 모두',
  (select count(*) from public.qz_list_contests()) = 7);
select test.ok('B6 외부인: 순위표', format('select * from public.qz_leaderboard(%L)', test.id('C_RUN')));
select test.check('외부인: 대회 정보에 자료 없음',
  (public.qz_get_contest(test.id('C_RUN')) ->> 'source_text') is null);
select test.check('외부인: 대회 정보에 문항·정답 키 없음',
  not (public.qz_get_contest(test.id('C_RUN')) ?| array['questions', 'correct_choice']));
reset role;

-- ───────── 역할 ─────────
set role authenticated;
select test.login(test.id('p1'));
select test.blocked('R1 정한 역할 바꾸기(qz_choose_role)', $q$ select public.qz_choose_role('setter') $q$);
select test.blocked('R20 역할 직접 수정', $q$ update public.qz_profiles set role = 'setter' $q$);
select test.login(test.id('n'));
select test.ok('역할 없는 사용자: 역할 한 번 고르기', $q$ select public.qz_choose_role('player') $q$);
select test.blocked('R1 두 번째 역할 고르기', $q$ select public.qz_choose_role('setter') $q$);

-- ───────── 대회 개최 ─────────
select test.login(test.id('p1'));
select test.blocked('R3 응시자가 대회 개최', $q$ select public.qz_create_contest('x', now() + interval '1 hour', now() + interval '2 hours') $q$);
select test.login(test.id('s1'));
select test.blocked('R6 과거 시작', $q$ select public.qz_create_contest('x', now() - interval '1 hour', now() + interval '1 hour') $q$);
select test.blocked('R6 길이 5분', $q$ select public.qz_create_contest('x', now() + interval '1 hour', now() + interval '65 minutes') $q$);
select test.blocked('R6 길이 24시간 1분', $q$ select public.qz_create_contest('x', now() + interval '1 hour', now() + interval '25 hours 1 minute') $q$);
select test.ok('R6 길이 6분', $q$ select public.qz_create_contest('x6', now() + interval '1 hour', now() + interval '66 minutes') $q$);
select test.ok('R6 길이 24시간', $q$ select public.qz_create_contest('x24', now() + interval '1 hour', now() + interval '25 hours') $q$);
select test.ok('R6 시작 = 현재 분(분 단위 입력)', $q$ select public.qz_create_contest('xnow', date_trunc('minute', now()), date_trunc('minute', now()) + interval '10 minutes') $q$);
select test.blocked('빈 이름', $q$ select public.qz_create_contest('  ', now() + interval '1 hour', now() + interval '2 hours') $q$);

-- 시작 전 대회(C_NEW)에서 자료·문항·승인
do $$ begin
  insert into test.ids values ('C_NEW', public.qz_create_contest('C_NEW', now() + interval '1 hour', now() + interval '2 hours',
    '세종대왕은 1443년에 훈민정음을 창제하였다. 한국에서 가장 높은 산은 한라산이다(2024년 국토지리정보원 기준).'));
end $$;
select test.ok('자료 저장', format($q$ select public.qz_save_source(%L, %L) $q$, test.id('C_NEW'),
  '세종대왕은 1443년에 훈민정음을 창제하였다. 한국에서 가장 높은 산은 한라산이다(2024년 국토지리정보원 기준).'));

do $$ begin
  insert into test.ids values ('Q_OK', public.qz_add_question(test.id('C_NEW'), '훈민정음을 창제한 해는?',
    array['1443년', '1446년', '1392년', '1592년'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', '국사 교과서 3장'));
  insert into test.ids values ('Q_SUP', public.qz_add_question(test.id('C_NEW'), '한국에서 가장 높은 산은?',
    array['한라산', '지리산', '설악산', '백두산'], 1, '', '한국에서 가장 높은 산은 한라산이다', '국토지리정보원'));
  insert into test.ids values ('Q_NOEV', public.qz_add_question(test.id('C_NEW'), '훈민정음 창제자는?',
    array['세종', '태종', '세조', '성종'], 1, '', '세종이 훈민정음을 만들었다고 한다.', '위키'));
  insert into test.ids values ('Q_NOSRC', public.qz_add_question(test.id('C_NEW'), '창제 연도는?',
    array['1443', '1444', '1445', '1446'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', ''));
  insert into test.ids values ('Q_DUP', public.qz_add_question(test.id('C_NEW'), '같은 선택지 문항',
    array['한라산', ' 한라산 ', '설악산', '지리산'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', '자료'));
  insert into test.ids values ('Q_EMPTYEV', public.qz_add_question(test.id('C_NEW'), '근거 없음',
    array['a', 'b', 'c', 'd'], 1, '', '', '자료'));
end $$;

select test.blocked('R21 최상급 표현 + 판단 기준 없음', format('select public.qz_approve_question(%L)', test.id('Q_SUP')));
select test.blocked('R21 근거 문장이 자료에 없음', format('select public.qz_approve_question(%L)', test.id('Q_NOEV')));
select test.blocked('R21 근거의 출처 없음', format('select public.qz_approve_question(%L)', test.id('Q_NOSRC')));
select test.blocked('R21 선택지 중복(공백만 다름)', format('select public.qz_approve_question(%L)', test.id('Q_DUP')));
select test.blocked('R21 근거 문장 빔', format('select public.qz_approve_question(%L)', test.id('Q_EMPTYEV')));
select test.ok('R21 조건을 지킨 초안 승인', format('select public.qz_approve_question(%L)', test.id('Q_OK')));
select test.ok('판단 기준을 넣고 수정', format($q$ select public.qz_update_question(%L, '한국에서 가장 높은 산은?',
  array['한라산', '지리산', '설악산', '백두산'], 1, '해발고도, 2024년 국토지리정보원 기준', '한국에서 가장 높은 산은 한라산이다', '국토지리정보원') $q$, test.id('Q_SUP')));
select test.ok('R21 최상급 + 판단 기준 있음 승인', format('select public.qz_approve_question(%L)', test.id('Q_SUP')));
select test.ok('R22 승인한 문항 수정', format($q$ select public.qz_update_question(%L, '한국에서 가장 높은 산은?',
  array['한라산', '한라산', '설악산', '백두산'], 1, '', '', '') $q$, test.id('Q_SUP')));
reset role;
select test.check('R22 승인 뒤 고치면 다시 초안', (select not approved from public.qz_questions where id = test.id('Q_SUP')));
set role authenticated;
select test.login(test.id('s1'));
select test.blocked('R22 고친 뒤 규칙 어긴 초안 승인', format('select public.qz_approve_question(%L)', test.id('Q_SUP')));

-- ───────── 리뷰어 지적(2026-12-09 rules-reviewer 1번·2번): 공백 문자로 승인 조건 피하기, 승인 뒤 자료 바꾸기 ─────────
do $$ begin
  insert into test.ids values ('Q_WS_NL', public.qz_add_question(test.id('C_NEW'), '줄바꿈만 다른 선택지',
    array['서울', E'서울\n', '부산', '대구'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', '자료'));
  insert into test.ids values ('Q_WS_TAB', public.qz_add_question(test.id('C_NEW'), '탭만 다른 선택지',
    array['서울', E'\t서울', '부산', '대구'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', '자료'));
  insert into test.ids values ('Q_WS_FULL', public.qz_add_question(test.id('C_NEW'), '전각 공백만 다른 선택지',
    array['서울', E'서울　', '부산', '대구'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', '자료'));
  insert into test.ids values ('Q_WS_SRC', public.qz_add_question(test.id('C_NEW'), '출처가 줄바꿈뿐',
    array['1443년', '1446년', '1392년', '1592년'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', E'\n'));
  insert into test.ids values ('Q_WS_CRI', public.qz_add_question(test.id('C_NEW'), '가장 먼저 창제된 문자는?',
    array['훈민정음', '이두', '향찰', '구결'], 1, E'\t', '세종대왕은 1443년에 훈민정음을 창제하였다.', '자료'));
end $$;
select test.blocked('H9 선택지 중복(줄바꿈만 다름)', format('select public.qz_approve_question(%L)', test.id('Q_WS_NL')));
select test.blocked('H9 선택지 중복(탭만 다름)', format('select public.qz_approve_question(%L)', test.id('Q_WS_TAB')));
select test.blocked('H9 선택지 중복(전각 공백만 다름)', format('select public.qz_approve_question(%L)', test.id('Q_WS_FULL')));
select test.blocked('H9 근거의 출처가 줄바꿈뿐', format('select public.qz_approve_question(%L)', test.id('Q_WS_SRC')));
select test.blocked('H9 최상급 + 판단 기준이 탭뿐', format('select public.qz_approve_question(%L)', test.id('Q_WS_CRI')));
select test.blocked('H9 본문이 줄바꿈뿐', format($q$ select public.qz_add_question(%L, E'\n', array['a','b','c','d'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', '자료') $q$, test.id('C_NEW')));

do $$ begin
  insert into test.ids values ('C_SRC', public.qz_create_contest('C_SRC', now() + interval '1 hour', now() + interval '2 hours',
    '세종대왕은 1443년에 훈민정음을 창제하였다.'));
  insert into test.ids values ('Q_SRC', public.qz_add_question(test.id('C_SRC'), '훈민정음을 창제한 해는?',
    array['1443년', '1446년', '1392년', '1592년'], 1, '', '세종대왕은 1443년에 훈민정음을 창제하였다.', '국사 교과서'));
end $$;
select test.ok('H10 자료에 근거가 있는 문항 승인', format('select public.qz_approve_question(%L)', test.id('Q_SRC')));
select test.ok('H10 승인 뒤 근거가 없는 자료로 바꿈', format($q$ select public.qz_save_source(%L, '전혀 다른 자료입니다.') $q$, test.id('C_SRC')));
reset role;
select test.check('H10 자료를 바꿔 근거가 자료에 없으면 승인이 풀림', (select not approved from public.qz_questions where id = test.id('Q_SRC')));
set role authenticated;
select test.login(test.id('s1'));

select test.login(test.id('s2'));
select test.blocked('R4 남의 대회에 문항 추가', format($q$ select public.qz_add_question(%L, 'x', array['a','b','c','d'], 1) $q$, test.id('C_NEW')));
select test.blocked('R4 남의 대회 문항 승인 취소', format('select public.qz_unapprove_question(%L)', test.id('Q_OK')));
select test.blocked('R4 남의 대회 문항 삭제', format('select public.qz_delete_question(%L)', test.id('Q_OK')));
select test.blocked('R4 남의 대회 문항 수정', format($q$ select public.qz_update_question(%L, 'x', array['a','b','c','d'], 1, '', '', '') $q$, test.id('Q_OK')));
select test.blocked('R4 남의 대회 시각 수정', format($q$ select public.qz_update_contest(%L, 'x', now() + interval '1 hour', now() + interval '2 hours') $q$, test.id('C_NEW')));
select test.blocked('R4 남의 대회 자료 수정', format($q$ select public.qz_save_source(%L, 'x') $q$, test.id('C_NEW')));
select test.blocked('R4 남의 대회 정답 보기', format('select * from public.qz_setter_questions(%L)', test.id('C_NEW')));
select test.blocked('남의 대회 AI 초안', format('select public.qz_ai_allowed(%L)', test.id('C_NEW')));
select test.check('남의 대회 정보에 자료 없음', (public.qz_get_contest(test.id('C_NEW')) ->> 'source_text') is null);

select test.login(test.id('s1'));
select test.ok('AI 초안 허가(자기 대회, 시작 전)', format('select public.qz_ai_allowed(%L)', test.id('C_NEW')));
select test.blocked('AI 초안 10초 안에 다시', format('select public.qz_ai_allowed(%L)', test.id('C_NEW')));
select test.ok('시작 전 대회 시각 수정', format($q$ select public.qz_update_contest(%L, 'C_NEW2', now() + interval '2 hours', now() + interval '3 hours') $q$, test.id('C_NEW')));

-- ───────── 시작한 대회(C_RUN): 출제자 변경 금지 ─────────
reset role;
insert into test.ids select 'Q_RUN_DRAFT', id from public.qz_questions where contest_id = test.id('C_RUN') and not approved limit 1;
insert into test.ids select 'Q_RUN_OK', id from public.qz_questions where contest_id = test.id('C_RUN') and approved limit 1;
set role authenticated;
select test.login(test.id('s1'));
select test.blocked('R9 시작 뒤 문항 추가', format($q$ select public.qz_add_question(%L, 'x', array['a','b','c','d'], 1) $q$, test.id('C_RUN')));
select test.blocked('R9 시작 뒤 문항 수정', format($q$ select public.qz_update_question(%L, 'x', array['a','b','c','d'], 1, '', '', '') $q$, test.id('Q_RUN_OK')));
select test.blocked('R9 시작 뒤 문항 삭제', format('select public.qz_delete_question(%L)', test.id('Q_RUN_OK')));
select test.blocked('R9 시작 뒤 승인', format('select public.qz_approve_question(%L)', test.id('Q_RUN_DRAFT')));
select test.blocked('R9 시작 뒤 승인 취소', format('select public.qz_unapprove_question(%L)', test.id('Q_RUN_OK')));
select test.blocked('R9 시작 뒤 시각 수정', format($q$ select public.qz_update_contest(%L, 'x', now() + interval '1 hour', now() + interval '2 hours') $q$, test.id('C_RUN')));
select test.blocked('R9 시작 뒤 자료 수정', format($q$ select public.qz_save_source(%L, 'x') $q$, test.id('C_RUN')));
select test.blocked('R9 시작 뒤 AI 초안', format('select public.qz_ai_allowed(%L)', test.id('C_RUN')));
select test.blocked('R2 출제자가 자기 대회 응시', format('select public.qz_start_attempt(%L)', test.id('C_RUN')));
select test.login(test.id('s2'));
select test.blocked('출제자 역할은 응시하지 않음', format('select public.qz_start_attempt(%L)', test.id('C_RUN')));

-- ───────── 응시 ─────────
select test.login(test.id('p1'));
select test.blocked('R7 시작 전 대회 응시', format('select public.qz_start_attempt(%L)', test.id('C_SOON')));
select test.blocked('R7 끝난 대회 응시', format('select public.qz_start_attempt(%L)', test.id('C_ENDED')));
select test.blocked('R8 승인 문항 4개', format('select public.qz_start_attempt(%L)', test.id('C_FEW')));
select test.blocked('R8 승인 문항 21개', format('select public.qz_start_attempt(%L)', test.id('C_MANY')));
select test.blocked('H2 응시자: correct_choice 직접 읽기', 'select correct_choice from public.qz_questions');
select test.ok('B3 응시 시작', format('select public.qz_start_attempt(%L)', test.id('C_RUN')));
select test.blocked('R10 두 번째 응시', format('select public.qz_start_attempt(%L)', test.id('C_RUN')));
reset role;
insert into test.ids select 'A_P1', id from public.qz_attempts where player_id = test.id('p1') and contest_id = test.id('C_RUN');
set role authenticated;
select test.login(test.id('p1'));

select test.check('R5 응시 문항은 승인 문항만(6개)',
  jsonb_array_length(public.qz_get_attempt(test.id('C_RUN')) -> 'questions') = 6);
select test.check('R11 다시 불러도 같은 응시',
  (public.qz_get_attempt(test.id('C_RUN')) ->> 'attempt_id')::uuid = test.id('A_P1'));
select test.check('H6 응시 화면 자료에 정답 없음',
  public.qz_get_attempt(test.id('C_RUN'))::text !~ 'correct');
select test.check('선택지 4개씩, 원래 번호 1~4가 한 번씩',
  (select bool_and((select array_agg((c ->> 'n')::int order by (c ->> 'n')::int) from jsonb_array_elements(q -> 'choices') c) = array[1,2,3,4])
   from jsonb_array_elements(public.qz_get_attempt(test.id('C_RUN')) -> 'questions') q));
select test.ok('R16 화면 이탈 기록 1', format('select public.qz_record_leave(%L)', test.id('A_P1')));
select test.check('R16 화면 이탈 기록 2', public.qz_record_leave(test.id('A_P1')) = 2);
select test.blocked('H3 응시자: 점수 직접 수정', 'update public.qz_attempts set score = 99');
select test.blocked('H3 응시자: 응답 직접 넣기', format($q$ insert into public.qz_responses values (%L, %L, 1) $q$, test.id('A_P1'), test.id('Q_RUN_OK')));

select test.login(test.id('p2'));
select test.blocked('R18 남의 응시 제출', format($q$ select public.qz_submit(%L, '{}') $q$, test.id('A_P1')));
select test.blocked('H4 남의 응시 이탈 기록', format('select public.qz_record_leave(%L)', test.id('A_P1')));
select test.check('H4 남의 응시는 안 보임(자기 응시 없음 → null)', public.qz_get_attempt(test.id('C_RUN')) is null);
select test.blocked('남의 대회 응시 목록', format('select * from public.qz_attempt_list(%L)', test.id('C_RUN')));

-- p1 제출: 정답 4개, 오답 1개, 고르지 않음 1개 + 이상한 값
reset role;
create temp table p1_answers as
  select jsonb_object_agg(id::text, case when rn <= 4 then correct_choice else 1 + (correct_choice % 4) end) as a
  from (select q.id, q.correct_choice, row_number() over (order by q.id) rn
        from public.qz_questions q where q.contest_id = test.id('C_RUN') and q.approved) t where rn <= 5;
grant select on p1_answers to authenticated;
set role authenticated;
select test.login(test.id('p1'));
select test.check('R14 제출: 점수 = 맞힌 수(4)',
  (public.qz_submit(test.id('A_P1'),
     (select a from p1_answers) || jsonb_build_object(test.id('Q_RUN_DRAFT')::text, 1, gen_random_uuid()::text, 2)
  ) ->> 'score')::int = 4);
select test.blocked('R12 두 번째 제출', format($q$ select public.qz_submit(%L, '{}') $q$, test.id('A_P1')));
select test.blocked('제출 뒤 이탈 기록', format('select public.qz_record_leave(%L)', test.id('A_P1')));
select test.check('R17 공개 시각 전 내 답안에 정답·맞고 틀림 없음',
  public.qz_my_answers(test.id('C_RUN'))::text !~ '(correct|is_correct)');
select test.check('B4 내 답안 점수', (public.qz_my_answers(test.id('C_RUN')) ->> 'score')::int = 4);
reset role;
select test.blocked('R12 DB 관리자라도 제출한 점수 변경 불가(트리거)',
  format('update public.qz_attempts set score = 6 where id = %L', test.id('A_P1')));
select test.blocked('R12 DB 관리자라도 제출한 답안 변경 불가(트리거)',
  format('update public.qz_responses set choice = 1 where attempt_id = %L', test.id('A_P1')));
select test.check('H7 응시에 없는 문항 답은 저장 안 됨',
  (select count(*) from public.qz_responses where attempt_id = test.id('A_P1')) = 5);

-- p2: 지각(시작 시각을 6분 전으로 옮겨 흉내)
set role authenticated;
select test.login(test.id('p2'));
select test.ok('p2 응시 시작', format('select public.qz_start_attempt(%L)', test.id('C_RUN')));
reset role;
insert into test.ids select 'A_P2', id from public.qz_attempts where player_id = test.id('p2') and contest_id = test.id('C_RUN');
update public.qz_attempts set started_at = now() - interval '315 seconds' where id = test.id('A_P2');
set role authenticated;
select test.login(test.id('p2'));
select test.check('R13 제한 시간 뒤 재진입해도 문항 6개 남음',
  jsonb_array_length(public.qz_get_attempt(test.id('C_RUN')) -> 'questions') = 6);
select test.check('R13 지각 제출 → late, 0점',
  (select r ->> 'status' = 'late' and (r ->> 'score')::int = 0
   from (select public.qz_submit(test.id('A_P2'), (select a from p1_answers)) r) t));

-- p3: 모두 맞힘
select test.login(test.id('p3'));
select test.ok('p3 응시 시작', format('select public.qz_start_attempt(%L)', test.id('C_RUN')));
reset role;
create temp table p3_answers as
  select a.id as attempt, jsonb_object_agg(q.id::text, q.correct_choice) as ans
  from public.qz_attempts a join public.qz_questions q on q.contest_id = a.contest_id and q.approved
  where a.player_id = test.id('p3') and a.contest_id = test.id('C_RUN') group by a.id;
grant select on p3_answers to authenticated;
set role authenticated;
select test.login(test.id('p3'));
select test.check('p3 모두 맞힘(6)',
  (public.qz_submit((select attempt from p3_answers), (select ans from p3_answers)) ->> 'score')::int = 6);

set role anon;
select test.login(null);
select test.check('B5·R13 순위표: 지각 제외, 2명',
  (select count(*) from public.qz_leaderboard(test.id('C_RUN'))) = 2);
select test.check('순위표 1위 응시자3',
  (select display_name from public.qz_leaderboard(test.id('C_RUN')) where rank = 1) = '응시자3');
select test.check('N3 순위표에 이메일 없음',
  (select string_agg(l::text, ',') from public.qz_leaderboard(test.id('C_RUN')) l) !~ '@');

set role authenticated;
select test.login(test.id('s1'));
select test.check('R16 출제자 응시 목록에 이탈 횟수',
  (select leave_count from public.qz_attempt_list(test.id('C_RUN')) where display_name = '응시자1') = 2);
select test.login(test.id('p1'));
select test.blocked('응시자: 응시 목록', format('select * from public.qz_attempt_list(%L)', test.id('C_RUN')));
select test.blocked('응시자: 출제자 문항 함수', format('select * from public.qz_setter_questions(%L)', test.id('C_RUN')));
reset role;

-- ───────── 정답 공개 시각 뒤(C_REVEAL: 10분 전에 끝남, 공개 = 종료+5분) ─────────
insert into public.qz_attempts (contest_id, player_id, started_at, submitted_at, score, is_late, question_order, choice_orders)
select test.id('C_REVEAL'), test.id('p1'), now() - interval '20 minutes', now() - interval '18 minutes', 0, false,
       array_agg(id order by id), jsonb_object_agg(id::text, '[1,2,3,4]'::jsonb)
from public.qz_questions where contest_id = test.id('C_REVEAL');
set role authenticated;
select test.login(test.id('p1'));
select test.check('R17 공개 시각 뒤 내 답안에 정답',
  (select bool_and(r ? 'correct_choice') from jsonb_array_elements(public.qz_my_answers(test.id('C_REVEAL')) -> 'rows') r));
select test.login(test.id('p2'));
select test.check('R18 공개 뒤에도 남의 답안은 안 보임', public.qz_my_answers(test.id('C_REVEAL')) is null);
reset role;

-- ───────── 같은 순위(C_TIE): 5점 10초, 5점 10.9초(버림 10초), 5점 12초, 3점 ─────────
insert into public.qz_attempts (contest_id, player_id, started_at, submitted_at, score, is_late, question_order, choice_orders)
values
  (test.id('C_TIE'), test.id('p1'), now() - interval '50 minutes', now() - interval '50 minutes' + interval '10 seconds', 5, false, '{}', '{}'),
  (test.id('C_TIE'), test.id('p2'), now() - interval '50 minutes', now() - interval '50 minutes' + interval '10.9 seconds', 5, false, '{}', '{}'),
  (test.id('C_TIE'), test.id('p3'), now() - interval '50 minutes', now() - interval '50 minutes' + interval '12 seconds', 5, false, '{}', '{}'),
  (test.id('C_TIE'), test.id('n'),  now() - interval '50 minutes', now() - interval '50 minutes' + interval '5 seconds', 3, false, '{}', '{}');
select test.check('R19 순위 1, 1, 3, 4',
  (select array_agg(rank order by rank) from public.qz_leaderboard(test.id('C_TIE'))) = array[1,1,3,4]);
select test.check('R14 걸린 시간은 초 단위 버림(10.9 → 10)',
  (select array_agg(elapsed order by rank, elapsed) from public.qz_leaderboard(test.id('C_TIE'))) = array[10,10,12,5]);

-- ───────── 함수 권한 점검: anon이 실행할 수 있는 qz_ 함수는 3개뿐 ─────────
select test.check('H5 anon 실행 가능 함수 = 목록·대회 정보·순위표',
  (select array_agg(p.proname::text order by p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname like 'qz\_%' and has_function_privilege('anon', p.oid, 'execute'))
  = array['qz_get_contest', 'qz_leaderboard', 'qz_list_contests']);
select test.check('H3 anon·authenticated의 qz_ 테이블 권한 없음',
  not exists (select 1 from information_schema.role_table_grants
              where table_schema = 'public' and table_name like 'qz\_%' and grantee in ('anon', 'authenticated', 'PUBLIC')));
select test.check('모든 qz_ 테이블 RLS 켜짐',
  (select bool_and(relrowsecurity) from pg_class where relnamespace = 'public'::regnamespace and relname like 'qz\_%' and relkind = 'r'));

-- ───────── 결과 ─────────
\o
select n, case when pass then 'PASS' else 'FAIL' end as result, label, detail from test.results order by n;
select count(*) filter (where pass) as pass, count(*) filter (where not pass) as fail from test.results;
