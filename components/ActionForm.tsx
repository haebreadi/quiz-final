'use client';

import { useActionState, useEffect, useRef } from 'react';
import { useSetResult } from './ResultProvider';
import type { ActionState } from '@/lib/action-state';

// 서버 액션 폼. 자바스크립트가 아직 안 붙은 상태에서도 제출됨(점진적 향상).
// 결과 안내는 화면에 하나뿐인 `result`에 보임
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
  const [state, formAction, pending] = useActionState(action, { ok: false, message: '', n: 0 });
  const setResult = useSetResult();
  const ref = useRef<HTMLFormElement>(null);

  useEffect(() => {
    if (state.n === 0) return;
    setResult(state.message);
    if (state.ok && resetOnOk) ref.current?.reset();
  }, [state, setResult, resetOnOk]);

  return (
    <form
      ref={ref}
      action={formAction}
      className={className}
      onSubmit={() => setResult('')}
    >
      <fieldset disabled={pending} style={{ border: 0, padding: 0, margin: 0, minWidth: 0 }}>
        {children}
      </fieldset>
    </form>
  );
}
