# 설계

## 1. 구조

```
브라우저 ──(서버 액션·라우트)──▶ Next.js(Vercel) ──(사용자 JWT + publishable 키)──▶ Supabase
                                     │                                         ├─ Auth(깃허브, 이메일)
                                     └──(서버 환경 변수 키)──▶ 오픈라우터       └─ Postgres: qz_ 테이블 + RPC 함수
```

- 접근 제한 방식: **강의 7장 방식과 8장 방식을 함께 씀**
  - 7장: 화면은 서버 컴포넌트가 그리고, 브라우저에는 그 사용자에게 보여도 되는 값만 보냄
  - 8장: Supabase 로그인 + 모든 `qz_` 테이블에 RLS를 켬
- 핵심 결정: **`qz_` 테이블은 `anon`, `authenticated`에 아무 권한도 주지 않는다.**
  모든 읽기·쓰기는 `security definer` RPC 함수로만 하며, 함수 안에서 `auth.uid()`와 `now()`로 규칙을 검사한다.
  - 까닭: publishable 키는 공개되므로 누구나 Supabase REST로 직접 요청할 수 있다.
    테이블 권한을 열어 두고 RLS 정책으로 열·시각 조건(정답 공개 시각, 제출 뒤 수정 금지 등)을 모두 표현하기는 어렵고 빠뜨리기 쉽다.
    함수 하나가 규칙 하나를 맡으면 시험과 검토가 쉽다.
  - Next.js 서버도 사용자 JWT로 같은 함수를 부르므로, 서버 코드에 실수가 있어도 DB가 막는다.
  - Vercel에는 secret 키를 두지 않는다(필요 없음).
- 함수 실행 권한: 기본으로 `PUBLIC`에 주어지는 실행 권한을 모두 회수하고, 필요한 역할에만 준다.
  - `anon`+`authenticated`: 대회 목록, 대회 정보, 순위표
  - `authenticated`만: 나머지

## 2. DB

### 2.1 테이블(공고 2.7.3 목록 + 더한 열)

| 테이블 | 공고의 열 | 더한 열(README에 명시) |
|---|---|---|
| `qz_profiles` | `user_id`, `display_name`, `role` | `created_at` |
| `qz_contests` | `id`, `setter_id`, `title`, `starts_at`, `ends_at` | `source_text`(대회 자료), `last_ai_at`(AI 호출 간격 제한), `created_at` |
| `qz_questions` | `id`, `contest_id`, `body`, `choices`(text[]), `correct_choice`, `approved` | `criterion`(판단 기준), `evidence`(근거 문장), `evidence_source`(근거의 출처), `origin`(`manual`/`ai`), `created_at`, `approved_at` |
| `qz_attempts` | `id`, `contest_id`, `player_id`, `started_at`, `submitted_at`, `score` | `is_late`, `leave_count`, `question_order`(uuid[]), `choice_orders`(jsonb) |
| `qz_responses` | `attempt_id`, `question_id`, `choice` | — |

관계: `qz_profiles 1─N qz_contests 1─N qz_questions`, `qz_contests 1─N qz_attempts 1─N qz_responses N─1 qz_questions`, `qz_profiles 1─N qz_attempts`

주요 제약
- `role in ('setter','player')`(처음에는 NULL), 역할을 한 번 정하면 트리거가 변경을 막음
- 대회 길이 `6분 ≤ ends_at - starts_at ≤ 24시간`
- `choices` 길이 4, `correct_choice`·`choice` 1~4
- `qz_attempts (contest_id, player_id)` 유일 → 대회당 1회
- `qz_responses (attempt_id, question_id)` 기본 키

### 2.2 시각

- 제한 시간 `L = 5분`. 지각: `submitted_at > started_at + L`
- 정답 공개 시각 `reveal_at = ends_at + L`
- 걸린 시간 `elapsed = floor(extract(epoch from submitted_at - started_at))`
- 입력 칸의 시각은 서버(Next.js)가 오프셋이 없으면 `+09:00`을 붙여 읽음(Vercel은 UTC로 돎)

### 2.3 RPC 함수와 검사하는 규칙

| 함수 | 누가 | 검사 |
|---|---|---|
| `qz_list_contests()` | 누구나 | 모든 대회(개수 제한 없음) |
| `qz_get_contest(id)` | 누구나 | 공개 정보만(문항·정답 없음) + 서버 시각 |
| `qz_leaderboard(id)` | 누구나 | 제한 시간 안 제출만, `rank()`, 이메일 없음 |
| `qz_me()` | 로그인 | 내 프로필 |
| `qz_choose_role(role)` | 로그인 | 역할이 NULL일 때만 |
| `qz_create_contest(...)` | 출제자 | 시작 ≥ 현재 분, 길이 6분~24시간 |
| `qz_update_contest(...)` | 자기 대회 | 시작 전, 위 조건 |
| `qz_save_source(...)` | 자기 대회 | 시작 전 |
| `qz_add_question(...)` | 자기 대회 | 시작 전, 형식 |
| `qz_update_question(...)` | 자기 대회 | 시작 전, 고치면 승인 해제 |
| `qz_delete_question(id)` | 자기 대회 | 시작 전 |
| `qz_approve_question(id)` | 자기 대회 | 시작 전, 2.5-3의 4가지 조건 |
| `qz_unapprove_question(id)` | 자기 대회 | 시작 전 |
| `qz_setter_questions(id)` | 자기 대회 | 정답 포함 |
| `qz_attempt_list(id)` | 자기 대회 | 응시별 이탈 횟수 등 |
| `qz_ai_allowed(id)` | 자기 대회 | 시작 전, 10초 간격 |
| `qz_start_attempt(id)` | 응시자 | 진행 중, 승인 문항 5~20개, 1회 |
| `qz_get_attempt(id)` | 자기 응시 | 섞은 순서, 정답 없음 |
| `qz_submit(id, answers)` | 자기 응시 | 1회, 서버 시각으로 지각 판정, 점수는 DB가 계산 |
| `qz_record_leave(id)` | 자기 응시 | 제출 전만 |
| `qz_my_answers(id)` | 자기 응시 | 정답은 공개 시각 뒤에만 |

### 2.4 프로필 만들기

- `auth.users`에 사용자가 생기면 트리거가 `qz_profiles` 행을 만든다(역할 NULL)
- `display_name`: 깃허브 `user_name` → `name` → `user-` + id 앞 6자리. 이메일은 쓰지 않는다(순위표에 이메일이 보이지 않게)
- 역할은 `user_metadata`(사용자가 고칠 수 있음)에서 읽지 않는다

## 3. 화면

| 주소 | 내용 | 주요 표지 |
|---|---|---|
| `/` | 대회 목록(전부), 대회 개최 링크(출제자) | `contest-link`, `contest-new`, `build-sha`, `submitter` |
| `/login` | 이메일 로그인, 깃허브 로그인 | `login-*` |
| `/role` | 역할 고르기(1회) | — |
| `/contests/new` | 대회 개최 | `contest-title`, `contest-starts`, `contest-ends`, `source-text`, `contest-save` |
| `/contests/[id]` | 대회 정보, 순위표, (출제자) 자료·AI 초안·문항 넣기·초안 카드·응시 목록, (응시자) 응시 시작·이어 풀기·내 답안 | `source-*`, `ai-draft`, `question-*`, `start-attempt`, `leave-count`, `my-*`, `leaderboard-row` 등 |
| `/contests/[id]/attempt` | 응시 화면(문항 전체, 이탈 횟수, 남은 시간) | `attempt-question`, `answer-choice`, `submit-answers`, `result` |

- 모든 화면 위에 「처음으로」 링크와 로그인 상태, 아래에 `build-sha`, `submitter`
- 금지한 동작: 시작 뒤 출제자 편집 칸은 숨김, 출제자에게는 응시 단추를 숨김, 규칙에 어긋난 승인은 누르면 「막힘」

## 4. 보안 점검 목록(설계 단계)

- 테이블 직접 접근: 권한 회수 + RLS 켬(정책 없음 = 모두 거부)
- 함수: `security definer`, `set search_path = ''`, 실행 권한 최소화
- 정답(`correct_choice`)은 출제자 함수와 공개 시각 뒤 `qz_my_answers`에서만 나감
- 점수·지각·시각은 DB가 계산, 클라이언트가 보낸 값을 믿지 않음
- 오픈 리디렉션: 로그인 콜백의 `next`는 `/`로 시작하고 `//`가 아닐 때만
- 응답 헤더: `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`
- AI: 자기 대회·시작 전·10초 간격·자료 2만 자 제한, 키는 서버 환경 변수
