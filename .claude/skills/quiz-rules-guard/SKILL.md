---
name: quiz-rules-guard
description: 퀴즈 대회 앱에 기능을 더하거나 DB·화면을 바꿀 때 쓰는 작업 절차. 새 규칙을 DB 함수로 막고, 시험을 먼저 더하고, 증거를 남기는 순서를 따른다.
---

# 기능을 바꿀 때의 절차

이 스킬은 「어떻게 만들지」의 절차다. 「잘 만들었는지」의 판단은 서브에이전트(`security-reviewer`, `rules-reviewer`)에게 맡긴다.

1. **규칙 찾기**: 바꿀 기능과 관련된 공고 절·번호를 `docs/기말_과제_공고_261126.md`와 `CLAUDE.md`(12/04 보완)에서 찾아 적는다.
2. **시험 먼저**: `tests/sql/10_rules.sql`에 막혀야 할 요청을 `test.blocked(...)`, 되어야 할 요청을 `test.ok(...)`로 더한다.
3. **DB 함수로 구현**: `db/migrations/`에 새 파일(`0002_...sql`)을 만들어
   - `security definer`, `set search_path = ''`
   - `public.qz_uid()`로 로그인 확인, 주인 확인, `now()`로 시각 확인
   - 금지한 요청은 `raise exception '막힘: ...'`
   - 끝에 `revoke all on function ... from public, anon, authenticated` 뒤 필요한 역할에만 `grant execute`
4. **서버 액션·화면**: `app/**/actions.ts`는 입력 모양만 보고 `supabase.rpc`를 부른다. 결과는 `lib/errors.ts`의 `blocked()`로 바꿔 `result`에 보인다. 표지 이름은 공고 2.6절 그대로.
5. **실행해서 확인**: `bash tests/sql/run.sh`, `npm run build`, 배포 뒤 `node tests/attack.mjs`. 출력 원문을 남긴다.
6. **틀린 곳을 찾으면**: 고치기 전에 커밋 → 증거(출력·캡처 + `git log -1 --oneline`) → 고친 커밋. 보고서 3.3절 5번 형식(가·나·다)으로 적는다.
7. **Supabase에 적용**: 마이그레이션을 SQL Editor나 Supabase MCP로 적용하고, 마감 전에 `db/schema.sql`을 다시 내보낸다.
