'use server';

import { revalidatePath } from 'next/cache';
import { createClient } from '@/lib/supabase/server';
import { blocked, isUuid } from '@/lib/errors';

export type SubmitResult = { ok: boolean; message: string; status?: 'submitted' | 'late' };

// 제출: 지각 여부와 점수는 DB가 서버 시각으로 정함(공고 2.2-5, 2.2-6)
export async function submitAnswers(
  contestId: string,
  attemptId: string,
  answers: Record<string, number>,
): Promise<SubmitResult> {
  if (!isUuid(contestId) || !isUuid(attemptId)) return { ok: false, message: '막힘: 잘못된 요청입니다' };
  const clean: Record<string, number> = {};
  for (const [k, v] of Object.entries(answers ?? {})) {
    if (isUuid(k) && Number.isInteger(v) && v >= 1 && v <= 4) clean[k] = v;
  }
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_submit', { p_attempt: attemptId, p_answers: clean });
  if (error) return blocked(error, '제출하지 못했습니다');
  revalidatePath(`/contests/${contestId}`);
  const r = data as { status: 'submitted' | 'late'; score: number; elapsed: number };
  if (r.status === 'late') {
    return {
      ok: true,
      status: 'late',
      message: `지각: 제한 시간(5분)이 지난 뒤 제출해 0점으로 처리했습니다. 순위표에는 들어가지 않습니다.`,
    };
  }
  return { ok: true, status: 'submitted', message: `제출: 점수 ${r.score}점, 걸린 시간 ${r.elapsed}초` };
}

// 화면 이탈 기록(공고 2.2-8). 막지는 않고 횟수만 늘림
export async function recordLeave(attemptId: string): Promise<{ ok: boolean; count?: number }> {
  if (!isUuid(attemptId)) return { ok: false };
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_record_leave', { p_attempt: attemptId });
  if (error) return { ok: false };
  return { ok: true, count: data as number };
}
