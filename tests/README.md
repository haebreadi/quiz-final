# 시험

| 시험 | 명령 | 대상 |
|---|---|---|
| SQL 규칙·허점 104건 | `bash tests/sql/run.sh` | 로컬 Postgres 16(Supabase `auth` 흉내) |
| 직접 요청 | 아래 | 배포한 Supabase |
| 키 유출 | `npm run build && bash tests/check-secrets.sh` | 저장소 이력, 빌드 파일 |

## SQL 시험

로컬에 Postgres 16이 있어야 함(맥: `brew install postgresql@16 && brew services start postgresql@16`).
시험용 DB `qz_test`를 새로 만들어 쓰므로 Supabase에는 영향이 없음.

```bash
PGUSER=$(whoami) bash tests/sql/run.sh
```

## 직접 요청 시험

비밀번호는 명령줄에만 넣음(파일·커밋에 적지 않음). 응시자1이 어떤 대회에 응시해 둔 상태면 R18·H4까지 시험함.

```bash
SUPABASE_URL=https://프로젝트ID.supabase.co SUPABASE_KEY=sb_publishable_... \
PW_SETTER1='...' PW_SETTER2='...' PW_PLAYER1='...' PW_PLAYER2='...' \
node tests/attack.mjs
```

출력을 보고서에 증거로 붙일 때는 같은 터미널에서 `git log -1 --oneline`도 함께 찍는다(공고 3.3절 5번 나.).
