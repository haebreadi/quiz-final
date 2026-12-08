import Link from 'next/link';
import { redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';
import { getViewer } from '@/lib/viewer';
import { contestStatus, formatKst, STATUS_LABEL } from '@/lib/time';

export const dynamic = 'force-dynamic';

type ContestRow = {
  id: string;
  title: string;
  starts_at: string;
  ends_at: string;
  setter_name: string;
  approved_count: number;
  server_now: string;
};

export default async function HomePage() {
  const viewer = await getViewer();
  if (viewer && !viewer.role) redirect('/role');

  const supabase = await createClient();
  // 시작 전·진행 중·끝난 대회를 모두, 개수 제한 없이(공고 2.6.1, 12/04 보완)
  const { data, error } = await supabase.rpc('qz_list_contests');
  const contests = (data ?? []) as ContestRow[];

  return (
    <>
      <h1>퀴즈 대회</h1>
      <p className="muted">
        응시 제한 시간은 5분입니다. 문항과 선택지 순서는 응시자마다 다르고, 응시 화면을 벗어난 횟수는 출제자에게 보입니다.
      </p>

      {viewer?.role === 'setter' ? (
        <p>
          <Link href="/contests/new" data-testid="contest-new">
            + 대회 개최
          </Link>
        </p>
      ) : null}
      {!viewer ? (
        <p className="muted">
          누구나 대회와 순위표를 볼 수 있습니다. 응시하거나 대회를 열려면 <Link href="/login">로그인</Link>하세요.
        </p>
      ) : null}

      <h2>대회 목록({contests.length}개)</h2>
      {error ? <p className="bad">대회 목록을 불러오지 못했습니다.</p> : null}
      {contests.length === 0 && !error ? <p className="muted">아직 대회가 없습니다.</p> : null}
      <ul className="plain">
        {contests.map((c) => {
          const status = contestStatus(c.starts_at, c.ends_at, c.server_now);
          return (
            <li key={c.id} className="card">
              <Link href={`/contests/${c.id}`} data-testid="contest-link">
                {c.title}
              </Link>
              <span className={`badge ${status}`}>{STATUS_LABEL[status]}</span>
              <div className="muted">
                {formatKst(c.starts_at)} ~ {formatKst(c.ends_at)} · 출제자 {c.setter_name} · 승인 문항{' '}
                {c.approved_count}개
              </div>
            </li>
          );
        })}
      </ul>
    </>
  );
}
