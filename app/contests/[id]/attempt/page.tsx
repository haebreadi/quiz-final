import Link from 'next/link';
import { notFound, redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';
import { getViewer } from '@/lib/viewer';
import { isUuid } from '@/lib/errors';
import { ResultProvider } from '@/components/ResultProvider';
import { AttemptClient, type AttemptData } from './AttemptClient';

export const dynamic = 'force-dynamic';

export default async function AttemptPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!isUuid(id)) notFound();
  const viewer = await getViewer();
  if (!viewer) redirect('/login');
  if (!viewer.role) redirect('/role');

  const supabase = await createClient();
  const { data: contest } = await supabase.rpc('qz_get_contest', { p_contest: id });
  if (!contest) notFound();

  // 응시는 대회 화면의 「응시 시작」으로만 만든다. 여기서는 이미 시작한 응시를 이어 풂(새로 고침·재진입)
  const { data } = await supabase.rpc('qz_get_attempt', { p_contest: id });
  const attempt = data as AttemptData | null;

  return (
    <ResultProvider>
      <p>
        <Link href={`/contests/${id}`}>← 대회 화면</Link>
      </p>
      <h1>{(contest as { title: string }).title} · 응시</h1>
      {!attempt ? (
        <p>
          아직 응시를 시작하지 않았습니다. <Link href={`/contests/${id}`}>대회 화면</Link>에서 응시를 시작하세요.
        </p>
      ) : attempt.submitted_at ? (
        <p>
          이미 제출했습니다(제출한 답안은 고칠 수 없습니다). <Link href={`/contests/${id}`}>대회 화면에서 내 답안 보기</Link>
        </p>
      ) : (
        <AttemptClient contestId={id} attempt={attempt} />
      )}
    </ResultProvider>
  );
}
