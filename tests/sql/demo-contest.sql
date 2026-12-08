-- 시험용 대회 1개를 바로 만듦(Supabase SQL Editor에서 실행). 출제자1의 대회, 지금 진행 중, 승인 문항 6개
-- 화면으로 문항 5개를 넣는 수고를 줄여 응시·제출·순위표를 빨리 시험하려는 것
-- 주의: 관리자 권한으로 바로 넣으므로 시작 시각 규칙(지금 이후)을 거치지 않음. 시험용 데이터임
with c as (
  insert into public.qz_contests (setter_id, title, starts_at, ends_at, source_text)
  select p.user_id, '시험 대회 2(SQL로 만든 시험용)', now() - interval '1 minute', now() + interval '60 minutes',
         '세종대왕은 1443년에 훈민정음을 창제하였다. 서울은 대한민국의 수도이다. 한강은 서울을 가로지른다. 남산의 높이는 약 270미터이다. 독도는 경상북도 울릉군에 속한다. 부산은 대한민국 제2의 도시이다.'
  from public.qz_profiles p join auth.users u on u.id = p.user_id
  where u.email = 'haewoong150+setter1@gmail.com'
  returning id
)
insert into public.qz_questions (contest_id, body, choices, correct_choice, approved, approved_at, evidence, evidence_source)
select c.id, q.body, q.choices, q.correct, true, now(), q.evidence, '시험 자료'
from c, (values
  ('훈민정음을 창제한 해는?', array['1443년','1446년','1392년','1592년'], 1, '세종대왕은 1443년에 훈민정음을 창제하였다.'),
  ('대한민국의 수도는?', array['부산','서울','인천','대구'], 2, '서울은 대한민국의 수도이다.'),
  ('서울을 가로지르는 강은?', array['낙동강','금강','한강','영산강'], 3, '한강은 서울을 가로지른다.'),
  ('남산의 높이는 약 몇 미터인가?', array['170미터','370미터','470미터','270미터'], 4, '남산의 높이는 약 270미터이다.'),
  ('독도가 속한 군은?', array['울릉군','울진군','영덕군','포항군'], 1, '독도는 경상북도 울릉군에 속한다.'),
  ('대한민국 제2의 도시는?', array['대전','광주','부산','울산'], 3, '부산은 대한민국 제2의 도시이다.')
) as q(body, choices, correct, evidence);

select id, title, starts_at, ends_at,
       (select count(*) from public.qz_questions q where q.contest_id = c.id and q.approved) as approved
  from public.qz_contests c order by created_at desc limit 3;
