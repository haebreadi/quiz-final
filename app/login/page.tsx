import { redirect } from 'next/navigation';
import { getViewer } from '@/lib/viewer';
import { LoginForm } from './LoginForm';
import { loginWithGithub } from './actions';

export const dynamic = 'force-dynamic';

export default async function LoginPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string }>;
}) {
  const viewer = await getViewer();
  if (viewer) redirect(viewer.role ? '/' : '/role');
  const { error } = await searchParams;

  return (
    <>
      <h1>로그인</h1>
      {error ? <p className="bad">로그인하지 못했습니다. 다시 시도하세요.</p> : null}

      <section className="card">
        <h2>깃허브로 로그인</h2>
        <form action={loginWithGithub}>
          <button type="submit" data-testid="login-github">
            깃허브로 로그인
          </button>
        </form>
        <p className="muted">처음 로그인하면 역할(출제자 또는 응시자)을 한 번 고릅니다. 고른 역할은 바꿀 수 없습니다.</p>
      </section>

      <section className="card">
        <h2>이메일로 로그인(채점용 계정)</h2>
        <LoginForm />
      </section>
    </>
  );
}
