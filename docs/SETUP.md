# 설정 절차(학생이 직접 함)

키와 비밀번호는 화면에 입력만 하고 파일·커밋·캡처에 남기지 않는다.

## 0. 설치와 로컬 실행

```bash
cd ~/ai-work/quiz-final
npm install
cp .env.example .env.local     # 값을 채움(.env.local은 커밋되지 않음)
npm run build                  # 오류가 나면 출력 원문을 클로드에게 보여 줌
npm run dev                    # http://localhost:3000
```

## 1. 깃허브 저장소(비공개)

1. github.com → New repository → 이름 예: `quiz-final`, **Private**, README 추가하지 않음
2. 터미널:
   ```bash
   git remote add origin https://github.com/<아이디>/quiz-final.git
   git push -u origin main
   ```

## 2. Supabase

1. 프로젝트 만들기(또는 강의 6·8장 프로젝트 재사용. 테이블 이름이 모두 `qz_`로 시작해 겹치지 않음)
2. **SQL Editor** → `db/migrations/0001_init.sql` 전체를 붙여 넣고 Run
3. **Authentication → Sign In / Providers**
   - Email: 켬. 「Confirm email」은 켠 채로 둠(채점용 계정은 아래에서 확인된 상태로 만듦)
   - GitHub: 3번에서 만든 Client ID·Secret을 넣고 켬
4. **Authentication → URL Configuration**
   - Site URL: `https://<배포주소>.vercel.app`
   - Redirect URLs: `https://<배포주소>.vercel.app/auth/callback`, `http://localhost:3000/auth/callback`
5. **채점용 계정 5개**(공고 4.2절 1번): Authentication → Users → Add user → Create new user
   - 이메일 `haewoong150+setter1@gmail.com` … `+player3@gmail.com`, 비밀번호는 **e-class 쪽지의 값 그대로**
   - **Auto Confirm User 켬**
   - 5개를 만든 뒤 SQL Editor에서 `db/seed-grading-accounts.sql` 실행 → 마지막 표가 5행, 역할·이름이 맞고 confirmed가 모두 true인지 확인
   - 역할은 한 번 정하면 트리거가 바꾸지 못하게 막으므로, 이메일 철자를 확인한 뒤 실행
6. **Project Settings → API Keys**: Project URL과 publishable 키를 `.env.local`과 Vercel에 넣음. secret 키는 어디에도 넣지 않음(필요 없음)

## 3. 깃허브 OAuth 앱

github.com → Settings → Developer settings → OAuth Apps → New OAuth App
- Homepage URL: `https://<배포주소>.vercel.app`
- Authorization callback URL: `https://<프로젝트ID>.supabase.co/auth/v1/callback`
- 만든 뒤 Client ID와 새 Client Secret을 Supabase GitHub 공급자에 넣음

## 4. 오픈라우터

openrouter.ai → Keys → Create Key. 키는 `.env.local`과 Vercel의 `OPENROUTER_API_KEY`에만 넣음.

## 5. Vercel

1. Add New → Project → 깃허브 저장소 가져오기(Framework: Next.js)
2. Environment Variables(Production):
   - `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`
   - `OPENROUTER_API_KEY`, `OPENROUTER_MODEL`(예: `openai/gpt-4o-mini`)
3. Deploy → 배포 주소를 2-4의 URL 설정, 3의 Homepage URL, `README.md`에 적음
4. Settings → Environment Variables에서 「Automatically expose System Environment Variables」가 켜져 있어야 `build-sha`가 나옴

## 6. 배포 뒤 확인

- 로그아웃 상태 첫 화면 아래에 `build-sha`(7자리)와 학번 끝 4자리 + 이름이 보이는지
- 화면 아래 제출자가 「1993 한예솔」로 보이는지
- `node tests/attack.mjs`(tests/README.md)로 직접 요청 시험
- Playwright MCP로 기본 기능 8가지 시험(`/testid-check` 명령)

## 7. 마감 전(12/14 23:59까지)

1. Supabase MCP로 「현재 qz_ 테이블, 제약, 정책, 함수, 권한을 SQL로 내보내 `db/schema.sql`에 저장해 줘」→ 커밋
2. `README.md` 앱 주소, 보고서 PDF를 `report/`에 넣고 커밋
3. `git status`가 깨끗한지 확인 → `git tag final` → `git push origin main --tags`
4. `git clone . ../제출용` → `제출용` 폴더 압축 → `학번_저장소.zip`
5. `tar -tf ../학번_저장소.zip | grep '.git/HEAD'`로 `.git` 포함 확인
6. 세션 내보내기(코드를 만들거나 고친 세션 모두) → zip 1개로 묶음
7. Supabase 대시보드에서 프로젝트가 일시정지되지 않았는지 확인(12/14, 12/15 아침)

## 8. 마감 뒤

- 아무것도 바꾸지 않음. 예외: 12/15 08:00까지 저장소 공개 전환, 일시정지된 DB 깨우기
