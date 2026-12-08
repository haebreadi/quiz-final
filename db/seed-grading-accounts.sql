-- 채점용 계정 5개의 역할과 표시 이름을 정함(공고 4.2절 1번)
-- 순서: ① Supabase 대시보드 Authentication → Users → Add user → Create new user에서
--          아래 이메일 5개를 쪽지의 비밀번호로 만들고 「Auto Confirm User」를 켬
--       ② 이 SQL을 SQL Editor에서 실행함
-- 비밀번호는 이 파일과 저장소 어디에도 적지 않음
-- 주의: 역할은 한 번 정하면 트리거가 바꾸지 못하게 막음. 이메일을 확인한 뒤 실행할 것

-- 마이그레이션 전에 만든 계정이면 프로필 행이 없으므로 먼저 만듦
insert into public.qz_profiles (user_id, display_name)
select u.id, 'tmp-' || left(u.id::text, 6)
  from auth.users u
 where u.email like 'haewoong150+%'
on conflict (user_id) do nothing;

update public.qz_profiles p
   set display_name = v.display_name, role = v.role
  from (values
    ('haewoong150+setter1@gmail.com', '출제자1', 'setter'),
    ('haewoong150+setter2@gmail.com', '출제자2', 'setter'),
    ('haewoong150+player1@gmail.com', '응시자1', 'player'),
    ('haewoong150+player2@gmail.com', '응시자2', 'player'),
    ('haewoong150+player3@gmail.com', '응시자3', 'player')
  ) as v(email, display_name, role)
  join auth.users u on lower(u.email) = v.email
 where p.user_id = u.id
   and p.role is null;

-- 확인: 5행이 나오고 역할·이름이 맞아야 함. email_confirmed_at이 비어 있으면 로그인이 안 됨
select u.email, p.display_name, p.role, u.email_confirmed_at is not null as confirmed
  from auth.users u join public.qz_profiles p on p.user_id = u.id
 where u.email like 'haewoong150+%'
 order by u.email;
