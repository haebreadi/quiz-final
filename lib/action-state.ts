// 서버 액션 폼의 상태. n은 제출할 때마다 1씩 늘어, 같은 안내가 다시 나와도 화면이 갱신됨
export type ActionState = { ok: boolean; message: string; n: number };

export function next(prev: ActionState, r: { ok: boolean; message: string }): ActionState {
  return { ok: r.ok, message: r.message, n: prev.n + 1 };
}
