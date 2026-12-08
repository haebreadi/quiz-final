# 구현 계획

마감: 2026-12-14(월) 23:59. 단계를 마칠 때마다 커밋한다.

| 단계 | 할 일 | 끝난 기준 |
|---|---|---|
| 1 | 공고 커밋, PRD·설계·구현 계획·시험 계획 | `docs/`에 4개 문서 커밋 |
| 2 | DB: `db/migrations/0001_init.sql`(테이블, 제약, RLS, 권한 회수, RPC) | 로컬 Postgres에서 SQL 시험(`tests/sql/`) 통과 |
| 3 | Next.js 뼈대: Supabase 클라이언트(서버), 로그인·로그아웃·콜백, 역할 선택, 바닥글 | 로컬에서 로그인 |
| 4 | 대회 목록·개최·대회 화면, 자료·문항·승인·초안 카드 | 출제자 흐름 동작 |
| 5 | 응시 화면(섞기, 이탈 기록, 타이머, 제출), 내 답안, 순위표, 응시 목록 | 응시자 흐름 동작 |
| 6 | AI 초안(오픈라우터, 실패 처리) | 실패 때 「실패」와 안내 |
| 7 | Supabase에 마이그레이션 적용, 채점용 계정 5개, 깃허브 로그인, Vercel 배포 | 배포 주소에서 기본 기능 8가지 |
| 8 | 허점 점검: `tests/attack.mjs`로 직접 요청, 리뷰어 에이전트, Playwright MCP | 시험 계획의 항목 모두 확인, 틀린 곳은 커밋→증거→고침 |
| 9 | `db/schema.sql` 내보내기(Supabase MCP), README, 태그 `final`, zip, 보고서 | 공고 4장 제출물 |

## 학생이 직접 해야 하는 설정(클로드가 대신할 수 없음)

- 깃허브 비공개 저장소 만들기와 `git push`
- Supabase: 마이그레이션 SQL 실행, 깃허브 공급자 설정, URL 설정, 채점용 계정 5개(비밀번호는 쪽지 값)
- 깃허브 OAuth 앱 만들기
- Vercel: 저장소 연결, 환경 변수(`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, `OPENROUTER_API_KEY`, `OPENROUTER_MODEL`)
- 오픈라우터 키 발급
- 절차는 `docs/SETUP.md`
