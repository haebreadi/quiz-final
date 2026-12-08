'use client';

import { ActionForm } from '@/components/ActionForm';
import { createContest } from './actions';

export function NewContestForm({ defaultStart, defaultEnd }: { defaultStart: string; defaultEnd: string }) {
  return (
    <ActionForm action={createContest} className="card">
      <div className="stack" style={{ display: 'grid', gap: 10 }}>
        <label>
          대회 이름
          <input name="title" required maxLength={100} data-testid="contest-title" />
        </label>
        <div className="grid2">
          <label>
            시작 시각(한국 시각)
            <input name="starts" type="datetime-local" required defaultValue={defaultStart} data-testid="contest-starts" />
          </label>
          <label>
            종료 시각(한국 시각)
            <input name="ends" type="datetime-local" required defaultValue={defaultEnd} data-testid="contest-ends" />
          </label>
        </div>
        <button type="submit" data-testid="contest-save">
          저장
        </button>
      </div>
    </ActionForm>
  );
}
