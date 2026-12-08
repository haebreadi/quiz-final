'use client';

import { useState, useTransition } from 'react';
import { ActionForm } from '@/components/ActionForm';
import { useSetResult } from '@/components/ResultProvider';
import {
  addQuestion,
  approveQuestion,
  deleteQuestion,
  sourceAction,
  startAttempt,
  unapproveQuestion,
  updateContest,
  updateQuestion,
} from './actions';

export type SetterQuestion = {
  id: string;
  body: string;
  choices: string[];
  correct_choice: number;
  approved: boolean;
  criterion: string;
  evidence: string;
  evidence_source: string;
  origin: 'manual' | 'ai';
};

// 자료 칸: 저장 단추와 AI 초안 단추(공고 2.6.4).
// 자동 초기화가 없도록 폼 액션 대신 직접 서버 액션을 부름(저장 뒤에도 칸의 글이 그대로 남음)
export function SourceEditor({ contestId, initial }: { contestId: string; initial: string }) {
  const [text, setText] = useState(initial);
  const [pending, start] = useTransition();
  const setResult = useSetResult();
  const run = (intent: 'save' | 'ai') => {
    setResult('');
    const fd = new FormData();
    fd.set('contest_id', contestId);
    fd.set('source', text);
    fd.set('intent', intent);
    start(async () => {
      const r = await sourceAction({ ok: false, message: '', n: 0 }, fd);
      setResult(r.message);
    });
  };
  return (
    <form
      className="card"
      onSubmit={(e) => {
        e.preventDefault();
        run('save');
      }}
    >
      <label>
        대회의 자료(붙여 넣은 글). 근거 문장은 이 자료에 그대로 들어 있어야 승인됩니다.
        <textarea
          name="source"
          rows={8}
          value={text}
          onChange={(e) => setText(e.target.value)}
          maxLength={50000}
          data-testid="source-text"
        />
      </label>
      <div className="row" style={{ marginTop: 8 }}>
        <button type="submit" disabled={pending} data-testid="source-save">
          자료 저장
        </button>
        <button type="button" disabled={pending} className="secondary" onClick={() => run('ai')} data-testid="ai-draft">
          {pending ? '처리 중…' : 'AI로 문항 초안 만들기'}
        </button>
      </div>
      <p className="muted">AI 초안은 자료를 먼저 저장한 뒤 만듭니다. 실패하면 아래 「문항 직접 넣기」 칸에 손으로 넣으세요.</p>
    </form>
  );
}

function QuestionFields({ q, testids }: { q?: SetterQuestion; testids: boolean }) {
  const t = (id: string) => (testids ? { 'data-testid': id } : {});
  return (
    <div style={{ display: 'grid', gap: 10 }}>
      <label>
        본문
        <textarea name="body" required rows={3} defaultValue={q?.body} {...t('question-body')} />
      </label>
      <div className="grid2">
        {[1, 2, 3, 4].map((i) => (
          <label key={i}>
            선택지 {i}
            <input name={`choice${i}`} required defaultValue={q?.choices[i - 1]} {...t(`question-choice-${i}`)} />
          </label>
        ))}
      </div>
      <label>
        정답(선택지 번호)
        <select name="correct" required defaultValue={q ? String(q.correct_choice) : ''} {...t('question-correct')}>
          <option value="" disabled>
            고르세요
          </option>
          {[1, 2, 3, 4].map((i) => (
            <option key={i} value={i}>
              {i}
            </option>
          ))}
        </select>
      </label>
      <label>
        판단 기준(가장·최초·최고·제일·최대·최소가 있으면 필수: 무엇으로 잰 것인지, 언제 기준인지)
        <input name="criterion" defaultValue={q?.criterion} {...t('question-criterion')} />
      </label>
      <label>
        근거 문장(자료에서 그대로 복사)
        <textarea name="evidence" rows={2} defaultValue={q?.evidence} {...t('question-evidence')} />
      </label>
      <label>
        근거의 출처(자료를 어디서 가져왔는지. 숫자·순위·연도는 특히)
        <input name="evidence_source" defaultValue={q?.evidence_source} {...t('question-evidence-source')} />
      </label>
    </div>
  );
}

export function NewQuestionForm({ contestId }: { contestId: string }) {
  return (
    <ActionForm action={addQuestion} className="card" resetOnOk>
      <input type="hidden" name="contest_id" value={contestId} />
      <QuestionFields testids />
      <div style={{ marginTop: 10 }}>
        <button type="submit" data-testid="question-save">
          초안으로 저장
        </button>
      </div>
    </ActionForm>
  );
}

// 초안 카드: 본문 글과 승인 단추가 같은 카드 안(12/04 보완). 다른 초안의 본문은 넣지 않음
export function DraftCard({ contestId, q }: { contestId: string; q: SetterQuestion }) {
  return (
    <article className="card">
      <h3>
        초안<span className="badge draft">{q.origin === 'ai' ? 'AI' : '직접'}</span>
      </h3>
      <p>{q.body}</p>
      <QuestionSummary q={q} />
      <div className="row" style={{ marginTop: 8 }}>
        <ActionForm action={approveQuestion}>
          <input type="hidden" name="contest_id" value={contestId} />
          <input type="hidden" name="question_id" value={q.id} />
          <button type="submit" data-testid="question-approve">
            승인
          </button>
        </ActionForm>
        <ActionForm action={deleteQuestion}>
          <input type="hidden" name="contest_id" value={contestId} />
          <input type="hidden" name="question_id" value={q.id} />
          <button type="submit" className="danger">
            삭제
          </button>
        </ActionForm>
      </div>
      <QuestionEditor contestId={contestId} q={q} />
    </article>
  );
}

// 고치기 칸은 누를 때만 그림(닫혀 있을 때 본문이 입력 칸 안에 한 번 더 들어가지 않게)
function QuestionEditor({ contestId, q }: { contestId: string; q: SetterQuestion }) {
  const [open, setOpen] = useState(false);
  if (!open) {
    return (
      <button type="button" className="link-button" style={{ marginTop: 8 }} onClick={() => setOpen(true)}>
        고치기
      </button>
    );
  }
  return (
    <div style={{ marginTop: 8 }}>
      <ActionForm action={updateQuestion}>
        <input type="hidden" name="contest_id" value={contestId} />
        <input type="hidden" name="question_id" value={q.id} />
        <QuestionFields q={q} testids={false} />
        <div className="row" style={{ marginTop: 8 }}>
          <button type="submit">고친 내용 저장(다시 초안이 됨)</button>
          <button type="button" className="secondary" onClick={() => setOpen(false)}>
            닫기
          </button>
        </div>
      </ActionForm>
    </div>
  );
}

export function ApprovedCard({ contestId, q, editable }: { contestId: string; q: SetterQuestion; editable: boolean }) {
  return (
    <article className="card">
      <h3>승인한 문항</h3>
      <p>{q.body}</p>
      <QuestionSummary q={q} />
      {editable ? (
        <ActionForm action={unapproveQuestion}>
          <input type="hidden" name="contest_id" value={contestId} />
          <input type="hidden" name="question_id" value={q.id} />
          <button type="submit" className="secondary" style={{ marginTop: 8 }}>
            승인 취소
          </button>
        </ActionForm>
      ) : null}
    </article>
  );
}

function QuestionSummary({ q }: { q: SetterQuestion }) {
  return (
    <ol className="muted" style={{ margin: '4px 0' }}>
      {q.choices.map((c, i) => (
        <li key={i}>
          {c}
          {i + 1 === q.correct_choice ? ' ← 출제자가 정한 답' : ''}
        </li>
      ))}
      <li style={{ listStyle: 'none' }}>판단 기준: {q.criterion || '(없음)'}</li>
      <li style={{ listStyle: 'none' }}>근거 문장: {q.evidence || '(없음)'}</li>
      <li style={{ listStyle: 'none' }}>근거의 출처: {q.evidence_source || '(없음)'}</li>
    </ol>
  );
}

export function EditContestForm({
  contestId,
  title,
  starts,
  ends,
}: {
  contestId: string;
  title: string;
  starts: string;
  ends: string;
}) {
  return (
    <details className="card">
      <summary>대회 이름·시각 고치기(시작 전만)</summary>
      <ActionForm action={updateContest}>
        <input type="hidden" name="contest_id" value={contestId} />
        <div style={{ display: 'grid', gap: 10, marginTop: 8 }}>
          <label>
            대회 이름
            <input name="title" required maxLength={100} defaultValue={title} />
          </label>
          <div className="grid2">
            <label>
              시작 시각(한국 시각)
              <input name="starts" type="datetime-local" required defaultValue={starts} />
            </label>
            <label>
              종료 시각(한국 시각)
              <input name="ends" type="datetime-local" required defaultValue={ends} />
            </label>
          </div>
          <button type="submit">고친 내용 저장</button>
        </div>
      </ActionForm>
    </details>
  );
}

export function StartAttemptButton({ contestId }: { contestId: string }) {
  return (
    <ActionForm action={startAttempt}>
      <input type="hidden" name="contest_id" value={contestId} />
      <button type="submit" data-testid="start-attempt">
        응시 시작(제한 시간 5분)
      </button>
    </ActionForm>
  );
}
