---
description: 규칙·허점 시험을 모두 실행하고, 출력 원문으로만 결과를 보고한다
---

아래를 차례로 **실행**하고, 각 명령의 출력 원문을 줄이지 말고(길면 앞뒤만 두고 「…줄임…」 표시) 보여 줘.

1. `git log -1 --oneline`
2. `bash tests/sql/run.sh` (로컬 Postgres가 없으면 「실행 못 함」이라고만 적기)
3. `npm run build`
4. `bash tests/check-secrets.sh`
5. 환경 변수가 있으면 `node tests/attack.mjs`

규칙:
- 실행하지 않은 것은 「실행하지 않음」으로 적는다. 출력 없이 「통과」라고 쓰지 않는다.
- FAIL이 하나라도 있으면 고치지 말고 먼저 알려 줘. 내가 커밋하고 증거를 남긴 뒤 고친다.
- 마지막에 FAIL 목록과 관련 공고 절·번호만 표로 정리한다.
