import Link from 'next/link';
import { notFound, redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';
import { getViewer } from '@/lib/viewer';
import { isUuid } from '@/lib/errors';
import { contestStatus, formatKst, STATUS_LABEL, toKstInput } from '@/lib/time';
import { ResultProvider } from '@/components/ResultProvider';
import {
  ApprovedCard,
  DraftCard,
  EditContestForm,
  NewQuestionForm,
  SourceEditor,
  StartAttemptButton,
  type SetterQuestion,
} from './parts';

export const dynamic = 'force-dynamic';
export const maxDuration = 60; // AI 초안 호출 대비

type Contest = {
  id: string;
  title: string;
  starts_at: string;
  ends_at: string;
  reveal_at: string;
  setter_name: string;
  is_owner: boolean;
  approved_count: number;
  source_text: string | null;
  server_now: string;
};
type BoardRow = { rank: number; display_name: string; score: number; elapsed: number };
type AttemptRow = {
  attempt_id: string;
  display_name: string;
  started_at: string;
  submitted_at: string | null;
  is_late: boolean | null;
  score: number | null;
  elapsed: number | null;
  leave_count: number;
};
type MyAttempt = { attempt_id: string; submitted_at: string | null } | null;
type MyAnswers = {
  score: number;
  is_late: boolean;
  elapsed: number;
  reveal: boolean;
  reveal_at: string;
  rows: { body: string; my_choice: string | null; correct_choice?: string; is_correct?: boolean }[];
} | null;

export default async function ContestPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!isUuid(id)) notFound();

  const viewer = await getViewer();
  if (viewer && !viewer.role) redirect('/role');

  const supabase = await createClient();
  const { data: contestData } = await supabase.rpc('qz_get_contest', { p_contest: id });
  const contest = contestData as Contest | null;
  if (!contest) notFound();

  const status = contestStatus(contest.starts_at, contest.ends_at, contest.server_now);
  const started = status !== 'upcoming';
  const isOwner = contest.is_owner;
  const isPlayer = viewer?.role === 'player';

  const { data: boardData } = await supabase.rpc('qz_leaderboard', { p_contest: id });
  const board = (boardData ?? []) as BoardRow[];

  let questions: SetterQuestion[] = [];
  let attempts: AttemptRow[] = [];
  if (isOwner) {
    const [q, a] = await Promise.all([
      supabase.rpc('qz_setter_questions', { p_contest: id }),
      supabase.rpc('qz_attempt_list', { p_contest: id }),
    ]);
    questions = (q.data ?? []) as SetterQuestion[];
    attempts = (a.data ?? []) as AttemptRow[];
  }

  let myAttempt: MyAttempt = null;
  let myAnswers: MyAnswers = null;
  if (isPlayer) {
    const [a, m] = await Promise.all([
      supabase.rpc('qz_get_attempt', { p_contest: id }),
      supabase.rpc('qz_my_answers', { p_contest: id }),
    ]);
    myAttempt = a.data as MyAttempt;
    myAnswers = m.data as MyAnswers;
  }

  const drafts = questions.filter((q) => !q.approved);
  const approved = questions.filter((q) => q.approved);

  return (
    <ResultProvider>
      <p>
        <Link href="/">← 처음으로(대회 목록)</Link>
      </p>
      <h1>
        {contest.title}
        <span className={`badge ${status}`}>{STATUS_LABEL[status]}</span>
      </h1>
      <ul className="plain muted">
        <li>시작: {formatKst(contest.starts_at)}</li>
        <li>종료: {formatKst(contest.ends_at)}</li>
        <li>정답 공개: {formatKst(contest.reveal_at)} (종료 시각 + 제한 시간 5분)</li>
        <li>
          출제자: {contest.setter_name} · 승인 문항 {contest.approved_count}개
        </li>
      </ul>

      {/* ───── 응시자 ───── */}
      {isPlayer ? (
        <section>
          <h2>응시</h2>
          {!myAttempt ? (
            <>
              <p className="muted">
                응시는 대회마다 한 번뿐이며, 시작하면 다시 시작할 수 없습니다. 제한 시간은 시작한 때부터 5분입니다. 응시 화면을 벗어난 횟수는
                출제자에게 보입니다.
              </p>
              <StartAttemptButton contestId={id} />
            </>
          ) : !myAttempt.submitted_at ? (
            <p>
              응시 중입니다. <Link href={`/contests/${id}/attempt`}>이어 풀기</Link>
            </p>
          ) : null}
          {myAnswers ? <MyAnswersView a={myAnswers} /> : null}
        </section>
      ) : null}

      {!viewer ? (
        <p className="muted">
          응시하려면 <Link href="/login">로그인</Link>하세요.
        </p>
      ) : null}
      {viewer?.role === 'setter' && !isOwner ? (
        <p className="muted">출제자 계정은 응시할 수 없습니다.</p>
      ) : null}

      {/* ───── 출제자(자기 대회) ───── */}
      {isOwner ? (
        <section>
          {started ? (
            <p className="warn">대회가 시작되어 문항·정답·시각·자료를 고치거나 승인할 수 없습니다.</p>
          ) : (
            <>
              <EditContestForm
                contestId={id}
                title={contest.title}
                starts={toKstInput(contest.starts_at)}
                ends={toKstInput(contest.ends_at)}
              />
              <h2>자료와 AI 초안</h2>
              <SourceEditor contestId={id} initial={contest.source_text ?? ''} />
              <h2>문항 직접 넣기</h2>
              <NewQuestionForm contestId={id} />
            </>
          )}

          <h2>초안({drafts.length}개)</h2>
          <p className="muted">
            승인하려면 근거 문장이 자료에 그대로 있어야 하고, 근거의 출처를 적어야 하며, 선택지 4개가 서로 달라야 합니다. 최상급 표현(가장·최초·최고·제일·최대·최소)이
            있으면 판단 기준도 적어야 합니다.
          </p>
          {drafts.length === 0 ? <p className="muted">초안이 없습니다.</p> : null}
          {drafts.map((q) =>
            started ? (
              <article key={q.id} className="card">
                <h3>초안(승인하지 않음)</h3>
                <p>{q.body}</p>
              </article>
            ) : (
              <DraftCard key={q.id} contestId={id} q={q} />
            ),
          )}

          <h2>승인한 문항({approved.length}개)</h2>
          <p className="muted">응시는 승인한 문항이 5개 이상 20개 이하일 때만 시작할 수 있습니다.</p>
          {approved.map((q) => (
            <ApprovedCard key={q.id} contestId={id} q={q} editable={!started} />
          ))}

          <h2>응시 목록</h2>
          {attempts.length === 0 ? (
            <p className="muted">아직 응시가 없습니다.</p>
          ) : (
            <table>
              <thead>
                <tr>
                  <th>응시자</th>
                  <th>시작</th>
                  <th>상태</th>
                  <th>점수</th>
                  <th>걸린 시간(초)</th>
                  <th>화면 이탈</th>
                </tr>
              </thead>
              <tbody>
                {attempts.map((a) => (
                  <tr key={a.attempt_id}>
                    <td>{a.display_name}</td>
                    <td>{formatKst(a.started_at)}</td>
                    <td>{!a.submitted_at ? '응시 중·미제출' : a.is_late ? '지각 제출' : '제출'}</td>
                    <td>{a.score ?? '-'}</td>
                    <td>{a.elapsed ?? '-'}</td>
                    <td data-testid="leave-count">{a.leave_count}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>
      ) : null}

      {/* ───── 순위표(누구나) ───── */}
      <h2>순위표</h2>
      <p className="muted">제한 시간 안에 제출한 응시만 보입니다. 점수가 같으면 걸린 시간이 짧은 사람이 앞섭니다.</p>
      {board.length === 0 ? (
        <p className="muted">아직 순위가 없습니다.</p>
      ) : (
        <table>
          <thead>
            <tr>
              <th>순위</th>
              <th>이름</th>
              <th>점수</th>
              <th>걸린 시간(초)</th>
            </tr>
          </thead>
          <tbody>
            {board.map((r, i) => (
              <tr key={i} data-testid="leaderboard-row">
                <td data-testid="rank">{r.rank}</td>
                <td data-testid="name">{r.display_name}</td>
                <td data-testid="score">{r.score}</td>
                <td data-testid="elapsed">{r.elapsed}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </ResultProvider>
  );
}

function MyAnswersView({ a }: { a: NonNullable<MyAnswers> }) {
  return (
    <section data-testid="my-answers" className="card">
      <h2 style={{ marginTop: 0 }}>내 답안</h2>
      <p>
        내 점수 <strong data-testid="my-score">{a.score}</strong> · 걸린 시간 {a.elapsed}초
        {a.is_late ? <span className="bad"> · 지각 제출(0점, 순위표 제외)</span> : null}
      </p>
      {!a.reveal ? (
        <p className="muted">문항별 결과는 {formatKst(a.reveal_at)} 뒤에 보입니다.</p>
      ) : null}
      <ol>
        {a.rows.map((r, i) => (
          <li key={i} data-testid="my-answer-row" style={{ marginBottom: 8 }}>
            <div>{r.body}</div>
            <div>
              내가 고른 답: <span data-testid="my-choice">{r.my_choice ?? '(고르지 않음)'}</span>
            </div>
            {a.reveal ? (
              <div className={r.is_correct ? 'ok' : 'bad'}>
                정답: <span data-testid="correct-choice">{r.correct_choice}</span> ({r.is_correct ? '맞음' : '틀림'})
              </div>
            ) : null}
          </li>
        ))}
      </ol>
    </section>
  );
}
