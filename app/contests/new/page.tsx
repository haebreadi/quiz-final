import Link from 'next/link';
import { redirect } from 'next/navigation';
import { getViewer } from '@/lib/viewer';
import { toKstInput } from '@/lib/time';
import { ResultProvider } from '@/components/ResultProvider';
import { NewContestForm } from './NewContestForm';

export const dynamic = 'force-dynamic';

export default async function NewContestPage() {
  const viewer = await getViewer();
  if (!viewer) redirect('/login');
  if (!viewer.role) redirect('/role');
  if (viewer.role !== 'setter') {
    return (
      <>
        <h1>대회 개최</h1>
        <p>출제자만 대회를 열 수 있습니다.</p>
        <Link href="/">처음으로</Link>
      </>
    );
  }

  // 기본값: 10분 뒤 시작, 30분 동안(한국 시각)
  const now = Date.now();
  const start = new Date(Math.ceil((now + 10 * 60_000) / 60_000) * 60_000);
  const end = new Date(start.getTime() + 30 * 60_000);

  return (
    <ResultProvider>
      <p>
        <Link href="/">← 처음으로</Link>
      </p>
      <h1>대회 개최</h1>
      <p className="muted">
        시각은 한국 시각입니다. 시작 시각은 지금 이후여야 하고, 대회 길이는 6분 이상 24시간 이하입니다. 시작한 뒤에는 문항과 시각을 고칠 수
        없습니다.
      </p>
      <NewContestForm defaultStart={toKstInput(start)} defaultEnd={toKstInput(end)} />
    </ResultProvider>
  );
}
