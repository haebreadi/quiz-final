'use client';

import Link from 'next/link';
import { useEffect, useRef, useState, useTransition } from 'react';
import { useSetResult } from '@/components/ResultProvider';
import { recordLeave, submitAnswers } from './actions';

export type AttemptData = {
  attempt_id: string;
  started_at: string;
  deadline: string;
  submitted_at: string | null;
  leave_count: number;
  server_now: string;
  questions: { id: string; body: string; choices: { n: number; text: string }[] }[];
};

function storageKey(attemptId: string) {
  return `qz-answers-${attemptId}`;
}

export function AttemptClient({ contestId, attempt }: { contestId: string; attempt: AttemptData }) {
  const setResult = useSetResult();
  const [answers, setAnswers] = useState<Record<string, number>>({});
  const [leaveCount, setLeaveCount] = useState(attempt.leave_count);
  const [done, setDone] = useState(false);
  const [pending, start] = useTransition();
  const doneRef = useRef(false);

  // 서버 시각 기준 남은 시간(브라우저 시계가 틀려도 서버와의 차이를 빼서 계산)
  const [offset] = useState(() => new Date(attempt.server_now).getTime() - Date.now());
  const deadline = new Date(attempt.deadline).getTime();
  // 서버에서 그릴 때와 브라우저 시각이 달라 생기는 불일치를 피하려고, 브라우저에서만 계산함
  const [remain, setRemain] = useState<number | null>(null);
  useEffect(() => {
    const tick = () => setRemain(Math.ceil((deadline - (Date.now() + offset)) / 1000));
    tick();
    const t = setInterval(tick, 500);
    return () => clearInterval(t);
  }, [deadline, offset]);

  // 고른 답은 새로 고침에 대비해 이 브라우저에만 임시 저장(제출 전까지)
  useEffect(() => {
    try {
      const saved = localStorage.getItem(storageKey(attempt.attempt_id));
      if (saved) setAnswers(JSON.parse(saved));
    } catch {
      /* 저장소를 못 쓰는 환경이면 무시 */
    }
  }, [attempt.attempt_id]);
  const choose = (qid: string, n: number) => {
    if (doneRef.current) return;
    setAnswers((prev) => {
      const nextAnswers = { ...prev, [qid]: n };
      try {
        localStorage.setItem(storageKey(attempt.attempt_id), JSON.stringify(nextAnswers));
      } catch {
        /* 무시 */
      }
      return nextAnswers;
    });
  };

  // 응시 화면 이탈 기록: 다른 탭(숨김)이나 다른 창(포커스 잃음)으로 가면 1번 셈. 돌아오면 다시 셀 준비
  useEffect(() => {
    let away = false;
    const leave = () => {
      if (away || doneRef.current) return;
      away = true;
      recordLeave(attempt.attempt_id).then((r) => {
        if (r.ok && typeof r.count === 'number') setLeaveCount(r.count);
      });
    };
    const back = () => {
      if (document.visibilityState === 'visible' && document.hasFocus()) away = false;
    };
    const onVisibility = () => (document.visibilityState === 'hidden' ? leave() : back());
    window.addEventListener('blur', leave);
    window.addEventListener('focus', back);
    document.addEventListener('visibilitychange', onVisibility);
    return () => {
      window.removeEventListener('blur', leave);
      window.removeEventListener('focus', back);
      document.removeEventListener('visibilitychange', onVisibility);
    };
  }, [attempt.attempt_id]);

  const submit = () => {
    setResult('');
    start(async () => {
      const r = await submitAnswers(contestId, attempt.attempt_id, answers);
      setResult(r.message);
      if (r.ok) {
        doneRef.current = true;
        setDone(true);
        try {
          localStorage.removeItem(storageKey(attempt.attempt_id));
        } catch {
          /* 무시 */
        }
      }
    });
  };

  const over = remain !== null && remain <= 0;
  const answered = Object.keys(answers).length;

  return (
    <>
      <div className="timer">
        <strong className={over ? 'bad' : remain !== null && remain <= 60 ? 'warn' : ''}>
          {remain === null
            ? '남은 시간 계산 중'
            : over
              ? '제한 시간이 지났습니다. 지금 내면 지각 제출(0점)입니다.'
              : `남은 시간 ${Math.floor(remain / 60)}분 ${String(remain % 60).padStart(2, '0')}초`}
        </strong>
        <span>
          {answered}/{attempt.questions.length}문항 답함
        </span>
        <span className={leaveCount > 0 ? 'warn' : 'muted'}>
          응시 화면을 {leaveCount}번 벗어났습니다. 이 횟수는 출제자에게 보입니다.
        </span>
      </div>

      {/* 문항 전체를 한 화면에(12/04 보완). 선택지는 그 문항 요소 안에 */}
      {attempt.questions.map((q, i) => (
        <section key={q.id} className="question" data-testid="attempt-question">
          <h3>
            {i + 1}. {q.body}
          </h3>
          <div className="choices">
            {q.choices.map((c) => (
              <button
                key={c.n}
                type="button"
                className="choice"
                aria-pressed={answers[q.id] === c.n}
                disabled={done}
                onClick={() => choose(q.id, c.n)}
                data-testid="answer-choice"
              >
                {c.text}
              </button>
            ))}
          </div>
        </section>
      ))}

      {done ? (
        <p>
          <Link href={`/contests/${contestId}`}>대회 화면에서 내 답안과 순위표 보기</Link>
        </p>
      ) : (
        <button type="button" onClick={submit} disabled={pending} data-testid="submit-answers">
          {pending ? '제출 중…' : '답안 제출(한 번만 낼 수 있음)'}
        </button>
      )}
    </>
  );
}
