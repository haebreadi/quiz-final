# 공정한 온라인 퀴즈 대회

- 앱 주소: https://(배포 뒤 적음).vercel.app  ← TODO
- 제출자: 한예솔
- 기술: Next.js(App Router) · Supabase(Auth, Postgres) · Vercel · 오픈라우터

## 쓰는 법

**출제자**
1. 깃허브나 채점용 이메일로 로그인한다. 처음이면 「출제자로 시작」을 고른다(바꿀 수 없음).
2. 첫 화면의 「대회 개최」에서 이름과 한국 시각으로 시작·종료 시각(6분~24시간)을 정한다.
3. 대회 화면에서 자료를 붙여 넣어 저장하고, AI 초안을 만들거나 문항을 직접 넣은 뒤 초안마다 「승인」한다(5~20개). 시작하면 고칠 수 없다. 응시 목록에서 응시자별 화면 이탈 횟수를 본다.

**응시자**
1. 로그인하고 「응시자로 시작」을 고른다.
2. 진행 중인 대회 화면에서 「응시 시작」을 누르고 5분 안에 답을 골라 제출한다(대회당 1번). 새로 고쳐도 같은 응시를 이어 푼다.
3. 제출하면 대회 화면에서 내 점수를 바로 보고, 정답 공개 시각(종료 + 5분) 뒤에 문항별 정답을 본다.

**외부인(로그인 안 함)**
1. 첫 화면에서 대회 목록을 본다.
2. 대회 이름을 눌러 대회 화면으로 간다.
3. 대회 화면 아래의 순위표를 본다.

## 접근 제한 방식

**2가지 방식을 함께 씀**(강의 7장 방식 + 강의 8장 방식)

- 8장: Supabase 로그인(깃허브, 이메일)과 모든 `qz_` 테이블의 RLS. 테이블에는 `anon`·`authenticated` 권한을 주지 않아 REST로 직접 읽거나 쓸 수 없다.
- 읽기·쓰기는 모두 `security definer` DB 함수로만 하며, 함수가 `auth.uid()`와 서버 시각으로 공고 2장의 규칙을 검사한다(`db/migrations/0001_init.sql`).
- 7장: 화면은 서버 컴포넌트가 그리고, 브라우저에는 그 사용자에게 보여도 되는 값만 보낸다. 오픈라우터 키는 서버 환경 변수에만 있고, Supabase secret 키는 앱에서 쓰지 않는다.

## DB 구조 변경(공고 2.7.3 목록에 더한 것)

테이블 이름과 목록의 열은 그대로 두고 열만 더했다. 테이블을 나누거나 열을 옮기지 않았다.

| 테이블 | 더한 열 | 쓰임 |
|---|---|---|
| `qz_profiles` | `created_at` | 만든 시각 |
| `qz_contests` | `source_text` | 대회의 자료(공고 2.5-4) |
|  | `last_ai_at` | AI 초안 호출 간격(10초) 제한 |
|  | `created_at` | 만든 시각 |
| `qz_questions` | `criterion` | 판단 기준 |
|  | `evidence` | 근거 문장 |
|  | `evidence_source` | 근거의 출처 |
|  | `origin` | `manual`(직접) 또는 `ai` |
|  | `created_at`, `approved_at` | 만든 시각, 승인 시각 |
| `qz_attempts` | `is_late` | 지각 제출 여부 |
|  | `leave_count` | 응시 화면 이탈 횟수 |
|  | `question_order`, `choice_orders` | 응시마다 섞은 문항·선택지 순서 |

`qz_profiles.role`은 처음에 비어 있고(NULL), 역할을 고르면 `setter`/`player`가 되며 그 뒤 바꿀 수 없다.

## 문서

| 문서 | 경로 |
|---|---|
| 공고 | `docs/기말_과제_공고_261126.md`, `.pdf`, `docs/기말_과제_공고_261204.pdf` |
| PRD | `docs/PRD.md` |
| 설계 | `docs/DESIGN.md` |
| 구현 계획 | `docs/PLAN.md` |
| 시험 계획 | `docs/TEST-PLAN.md` |
| 설정 절차 | `docs/SETUP.md` |
| DB 정의 | `db/schema.sql`(마감 판, Supabase에서 내보냄), `db/migrations/` |
| 커스텀 명령어 | `.claude/commands/check-rules.md`, `.claude/commands/testid-check.md` |
| 서브에이전트 | `.claude/agents/security-reviewer.md`, `.claude/agents/rules-reviewer.md` |
| 스킬 | `.claude/skills/quiz-rules-guard/SKILL.md` |
| 시험 | `tests/README.md` |
| 보고서 | `report/` |
