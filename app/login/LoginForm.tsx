'use client';

import { useActionState } from 'react';
import { loginWithPassword } from './actions';

export function LoginForm() {
  const [state, action, pending] = useActionState(loginWithPassword, { message: '' });
  return (
    <form action={action} className="stack">
      <label>
        이메일
        <input name="email" type="email" autoComplete="username" required data-testid="login-email" />
      </label>
      <label>
        비밀번호
        <input
          name="password"
          type="password"
          autoComplete="current-password"
          required
          data-testid="login-password"
        />
      </label>
      <button type="submit" disabled={pending} data-testid="login-submit">
        로그인
      </button>
      {state.message ? <p className="bad">{state.message}</p> : null}
    </form>
  );
}
