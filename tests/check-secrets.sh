#!/usr/bin/env bash
# 키가 저장소 이력이나 브라우저로 가는 파일에 들어가지 않았는지 확인(공고 2.7.1, 3.2절 3번)
# 사용: npm run build 뒤에 bash tests/check-secrets.sh
cd "$(dirname "$0")/.."
PAT='sk-or-v1-[A-Za-z0-9]+|sb_secret_[A-Za-z0-9_-]+|postgres(ql)?://[^[:space:]]*:[^[:space:]]*@'
echo "== git log -1 --oneline"; git log -1 --oneline
echo "== 저장소 이력 전체(git log -p)에서 키 모양 찾기"
git log -p --all | grep -nE "$PAT" | head -20 || true
echo "== 브라우저로 내려가는 빌드 파일(.next/static)에서 키 모양 찾기"
if [ -d .next/static ]; then
  grep -rEl "$PAT" .next/static | head -20 || true
  grep -rl "OPENROUTER" .next/static | head -5 || true
else
  echo "(.next/static 없음: 먼저 npm run build)"
fi
echo "== 위 두 절에 파일·줄이 하나도 안 나오면 통과"
