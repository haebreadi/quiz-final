// 화면 아래 제출자 표시(공고 2.6.9): 「학번 끝 4자리 + 이름」
// 마감 뒤에는 바꾸면 안 됨(앱 코드)
export const SUBMITTER = '1993 한예솔';

// 응시 제한 시간(초). DB 함수의 interval '5 minutes'와 같아야 함
export const TIME_LIMIT_SECONDS = 300;

export function buildSha(): string {
  const sha =
    process.env.NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA ?? process.env.VERCEL_GIT_COMMIT_SHA ?? 'local';
  return sha.slice(0, 7);
}
