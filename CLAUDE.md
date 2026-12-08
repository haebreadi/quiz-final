# CLAUDE.md

## 이 저장소

기말 과제 「공정한 온라인 퀴즈 대회 웹 앱」. Next.js(App Router) + Supabase + Vercel.
규칙의 원본은 `docs/기말_과제_공고_261126.md`와 `docs/기말_과제_공고_261204.pdf`이다. 일을 시작하기 전에 공고를 읽는다.
문서: `docs/PRD.md`, `docs/DESIGN.md`, `docs/PLAN.md`, `docs/TEST-PLAN.md`, 설정 절차 `docs/SETUP.md`.

## 12/04 보완 6건(공고 PDF의 파란 글자)

1. 제한 시간이 지난 뒤 응시 화면에 다시 들어와도 문항과 선택지가 남아 있어 고르고 낼 수 있어야 함(채점은 300초 + 약 15초 뒤 제출)
2. 첫 화면 대회 목록은 시작 전·진행 중·끝난 대회를 모두, 50개여도 한 화면에(쪽 나누기·더 보기·개수 제한 없음)
3. 응시 화면은 문항 전체를 한 화면에. `answer-choice`는 그 문항의 `attempt-question` 요소 안에
4. 채점 프로그램은 문항을 넣기 전에 `source-text`에 자료를 넣음(`source-save`가 있으면 누름)
5. 초안 카드: 본문 글과 `question-approve`가 같은 카드 안. 다른 초안의 본문이 섞이지 않음. 본문은 입력 칸 값이 아니라 글자로
6. 마감 뒤 앱 코드 변경 금지. 문서는 `*.md`, 맨 위 `docs/ report/ .claude/ tests/`, `*.test.*`, `*.spec.*`뿐

## 지킬 원칙

- **규칙은 DB가 막는다.** 모든 `qz_` 테이블은 `anon`·`authenticated` 권한이 없고 RLS가 켜져 있다. 읽기·쓰기는 `db/migrations/`의 `security definer` 함수로만 한다. 새 기능도 함수로 만들고, 함수마다 `auth.uid()`와 `now()`로 검사한다.
- 화면에서 숨기는 것은 표시일 뿐이다. 숨겼다고 「막았다」고 보고하지 않는다.
- 시각 판단은 DB의 `now()`만 쓴다. 클라이언트가 보낸 시각·점수를 믿지 않는다.
- 시각 입력 칸은 한국 시각이다. 오프셋이 없으면 `+09:00`을 붙여 읽는다(`lib/time.ts`).
- 키(오픈라우터, Supabase secret, DB 비밀번호)와 채점용 비밀번호는 코드·커밋·로그에 넣지 않는다. 서버 환경 변수만 쓴다. `NEXT_PUBLIC_`에 비밀을 넣지 않는다.
- 이메일은 어느 화면에도 보이지 않는다.
- `data-testid` 이름은 공고 2.6절 그대로. 목록에 없는 이름을 만들지 않는다.
- 2.7.3항 테이블·열 이름을 바꾸지 않는다. 열을 더하면 `README.md`의 「DB 구조 변경」에 적는다.

## 보고할 때

- 「확인했다」, 「통과했다」, 「막았다」는 실제로 명령이나 도구를 실행해 본 결과가 있을 때만 쓴다. 실행하지 않았으면 「실행하지 않음」이라고 쓴다.
- 틀린 곳을 찾으면 고치기 전에 커밋하라고 먼저 알린다(학생이 증거를 남겨야 함).

## 명령

- `npm run dev` / `npm run build` / `npm run lint`
- SQL 시험: `bash tests/sql/run.sh`(로컬 Postgres 16 필요)
- 직접 요청 시험: `node tests/attack.mjs`(환경 변수는 `tests/README.md`)
