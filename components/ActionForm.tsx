'use client';

import { useActionState, useEffect, useRef } from 'react';
import { useSetResult } from './ResultProvider';
import type { ActionState } from '@/lib/action-state';

// 서버 액션 폼. 결과 안내는 화면에 하나뿐인 `result`에 보임.
// 결과는 서버 액션이 끝난 그 자리에서 바로 `result`에 넣는다.
// (전에는 폼 컴포넌트의 effect에서 넣었는데, 승인·삭제처럼 성공하면 카드가 사라지는 경우
//  effect가 돌기 전에 폼이 없어져 이전 안내(예: 「막힘」)가 그대로 남는 버그가 있었음)
export function ActionForm({
  action,
  children,
  className,
  resetOnOk = false,
}: {
  action: (prev: ActionState, formData: FormData) => Promise<ActionState>;
  children: React.ReactNode;
  className?: string;
  resetOnOk?: boolean;
}) {
  const setResult = useSetResult();
  const ref = useRef<HTMLFormElement>(null);
  const [state, formAction, pending] = useActionState(
    async (prev: ActionState, formData: FormData) => {
      setResult('');
      const r = await action(prev, formData);
      setResult(r.message);
      return r;
    },
    { ok: false, message: '', n: 0 },
  );

  useEffect(() => {
    if (state.n > 0 && state.ok && resetOnOk) ref.current?.reset();
  }, [state, resetOnOk]);

  return (
    <form ref={ref} action={formAction} className={className}>
      <fieldset disabled={pending} style={{ border: 0, padding: 0, margin: 0, minWidth: 0 }}>
        {children}
      </fieldset>
    </form>
  );
}
