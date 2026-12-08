import { redirect } from 'next/navigation';
import { getViewer } from '@/lib/viewer';
import { chooseRole } from './actions';

export const dynamic = 'force-dynamic';

export default async function RolePage() {
  const viewer = await getViewer();
  if (!viewer) redirect('/login');
  if (viewer.role) redirect('/');

  return (
    <>
      <h1>역할 고르기</h1>
      <p>
        <strong>한 번 고른 역할은 바꿀 수 없습니다.</strong> 출제자는 대회를 열고 문항을 냅니다. 응시자는 대회에 응시합니다.
      </p>
      <div className="row">
        <form action={chooseRole}>
          <input type="hidden" name="role" value="setter" />
          <button type="submit">출제자로 시작</button>
        </form>
        <form action={chooseRole}>
          <input type="hidden" name="role" value="player" />
          <button type="submit" className="secondary">
            응시자로 시작
          </button>
        </form>
      </div>
    </>
  );
}
