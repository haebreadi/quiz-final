'use server';

// 대회 화면의 서버 액션. 모든 규칙 검사는 DB 함수가 하며, 여기서는 입력 모양만 확인한다.
import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';
import { blocked, isUuid } from '@/lib/errors';
import { next, type ActionState } from '@/lib/action-state';
import { parseKstInput } from '@/lib/time';
import { generateDrafts } from '@/lib/ai';

const BAD = { ok: false, message: '막힘: 잘못된 요청입니다' };

function s(fd: FormData, k: string): string {
  return String(fd.get(k) ?? '');
}

function questionFields(fd: FormData) {
  return {
    p_body: s(fd, 'body').trim(),
    p_choices: [1, 2, 3, 4].map((i) => s(fd, `choice${i}`).trim()),
    p_correct: Number(s(fd, 'correct')),
    p_criterion: s(fd, 'criterion').trim(),
    p_evidence: s(fd, 'evidence').trim(),
    p_evidence_source: s(fd, 'evidence_source').trim(),
  };
}

async function saveSource(prev: ActionState, fd: FormData): Promise<ActionState> {
  const contestId = s(fd, 'contest_id');
  if (!isUuid(contestId)) return next(prev, BAD);
  const supabase = await createClient();
  const { error } = await supabase.rpc('qz_save_source', { p_contest: contestId, p_source: s(fd, 'source') });
  if (error) return next(prev, blocked(error));
  revalidatePath(`/contests/${contestId}`);
  return next(prev, { ok: true, message: '저장: 자료를 저장했습니다' });
}

// AI 초안: 칸에 있는 자료를 먼저 저장하고, DB가 허락하면(자기 대회·시작 전·10초 간격) 오픈라우터를 부름.
// 실패하면 「실패」로 알리고 손으로 넣는 칸을 안내함(공고 2.5-2, 강의 6장 실패 처리)
async function aiDraft(prev: ActionState, fd: FormData): Promise<ActionState> {
  const contestId = s(fd, 'contest_id');
  if (!isUuid(contestId)) return next(prev, BAD);
  const manual = '아래 「문항 직접 넣기」 칸에 손으로 문항을 넣으세요.';
  const source = s(fd, 'source');
  if (!source.trim()) {
    return next(prev, { ok: false, message: `실패: 자료가 비어 있어 AI 초안을 만들지 못했습니다. ${manual}` });
  }
  const supabase = await createClient();

  // 자기 대회·시작 전·10초 간격은 DB가 검사. 거부되면 그 까닭을 「실패」로 알림
  const saved = await supabase.rpc('qz_save_source', { p_contest: contestId, p_source: source });
  if (saved.error) {
    return next(prev, { ok: false, message: `실패: ${blocked(saved.error).message.replace(/^막힘:\s*/, '')}. ${manual}` });
  }
  const allowed = await supabase.rpc('qz_ai_allowed', { p_contest: contestId });
  if (allowed.error) {
    return next(prev, { ok: false, message: `실패: ${blocked(allowed.error).message.replace(/^막힘:\s*/, '')}. ${manual}` });
  }

  let drafts;
  try {
    drafts = await generateDrafts(String(allowed.data ?? ''));
  } catch (e) {
    console.error('[ai]', e instanceof Error ? e.message : e);
    revalidatePath(`/contests/${contestId}`);
    return next(prev, { ok: false, message: `실패: AI가 초안을 만들지 못했습니다. ${manual}` });
  }

  let added = 0;
  for (const d of drafts) {
    const { error } = await supabase.rpc('qz_add_question', {
      p_contest: contestId,
      p_body: d.body,
      p_choices: d.choices,
      p_correct: d.correct,
      p_criterion: d.criterion,
      p_evidence: d.evidence,
      p_evidence_source: d.evidence_source,
      p_origin: 'ai',
    });
    if (!error) added += 1;
  }
  revalidatePath(`/contests/${contestId}`);
  if (added === 0) return next(prev, { ok: false, message: `실패: AI 초안을 저장하지 못했습니다. ${manual}` });
  return next(prev, {
    ok: true,
    message: `AI 초안 ${added}개를 만들었습니다. 초안을 확인하고 근거·출처를 고친 뒤 승인하세요.`,
  });
}

export async function sourceAction(prev: ActionState, fd: FormData): Promise<ActionState> {
  return fd.get('intent') === 'ai' ? aiDraft(prev, fd) : saveSource(prev, fd);
}

export async function addQuestion(prev: ActionState, fd: FormData): Promise<ActionState> {
  const contestId = s(fd, 'contest_id');
  if (!isUuid(contestId)) return next(prev, BAD);
  const supabase = await createClient();

  // 자료 칸이 같은 폼에 있으면 함께 저장(source-save를 누르지 않은 경우 대비)
  if (fd.has('source')) {
    const saved = await supabase.rpc('qz_save_source', { p_contest: contestId, p_source: s(fd, 'source') });
    if (saved.error) return next(prev, blocked(saved.error));
  }
  const { error } = await supabase.rpc('qz_add_question', {
    p_contest: contestId,
    ...questionFields(fd),
    p_origin: 'manual',
  });
  if (error) return next(prev, blocked(error, '문항을 저장하지 못했습니다'));
  revalidatePath(`/contests/${contestId}`);
  return next(prev, { ok: true, message: '저장: 초안으로 저장했습니다. 아래 초안 목록에서 승인하세요.' });
}

export async function updateQuestion(prev: ActionState, fd: FormData): Promise<ActionState> {
  const contestId = s(fd, 'contest_id');
  const questionId = s(fd, 'question_id');
  if (!isUuid(contestId) || !isUuid(questionId)) return next(prev, BAD);
  const supabase = await createClient();
  const f = questionFields(fd);
  const { error } = await supabase.rpc('qz_update_question', {
    p_question: questionId,
    p_body: f.p_body,
    p_choices: f.p_choices,
    p_correct: f.p_correct,
    p_criterion: f.p_criterion,
    p_evidence: f.p_evidence,
    p_evidence_source: f.p_evidence_source,
  });
  if (error) return next(prev, blocked(error, '문항을 고치지 못했습니다'));
  revalidatePath(`/contests/${contestId}`);
  return next(prev, { ok: true, message: '저장: 고쳤습니다. 고친 문항은 다시 초안이 되어 승인해야 합니다.' });
}

async function questionOp(
  prev: ActionState,
  fd: FormData,
  fn: 'qz_approve_question' | 'qz_unapprove_question' | 'qz_delete_question',
  done: string,
): Promise<ActionState> {
  const contestId = s(fd, 'contest_id');
  const questionId = s(fd, 'question_id');
  if (!isUuid(contestId) || !isUuid(questionId)) return next(prev, BAD);
  const supabase = await createClient();
  const { error } = await supabase.rpc(fn, { p_question: questionId });
  if (error) return next(prev, blocked(error));
  revalidatePath(`/contests/${contestId}`);
  return next(prev, { ok: true, message: done });
}

export async function approveQuestion(prev: ActionState, fd: FormData) {
  return questionOp(prev, fd, 'qz_approve_question', '승인했습니다');
}
export async function unapproveQuestion(prev: ActionState, fd: FormData) {
  return questionOp(prev, fd, 'qz_unapprove_question', '승인을 취소했습니다');
}
export async function deleteQuestion(prev: ActionState, fd: FormData) {
  return questionOp(prev, fd, 'qz_delete_question', '삭제했습니다');
}

export async function updateContest(prev: ActionState, fd: FormData): Promise<ActionState> {
  const contestId = s(fd, 'contest_id');
  if (!isUuid(contestId)) return next(prev, BAD);
  const starts = parseKstInput(fd.get('starts'));
  const ends = parseKstInput(fd.get('ends'));
  if (!starts || !ends) return next(prev, { ok: false, message: '막힘: 시각 형식이 맞지 않습니다' });
  const supabase = await createClient();
  const { error } = await supabase.rpc('qz_update_contest', {
    p_contest: contestId,
    p_title: s(fd, 'title').trim(),
    p_starts: starts,
    p_ends: ends,
  });
  if (error) return next(prev, blocked(error));
  revalidatePath(`/contests/${contestId}`);
  revalidatePath('/');
  return next(prev, { ok: true, message: '저장: 대회 정보를 고쳤습니다' });
}

export async function startAttempt(prev: ActionState, fd: FormData): Promise<ActionState> {
  const contestId = s(fd, 'contest_id');
  if (!isUuid(contestId)) return next(prev, BAD);
  const supabase = await createClient();
  // 응시자인지, 진행 중인지, 승인 문항 5~20개인지, 처음인지는 DB 함수가 검사함
  const { error } = await supabase.rpc('qz_start_attempt', { p_contest: contestId });
  if (error) return next(prev, blocked(error, '응시를 시작하지 못했습니다'));
  redirect(`/contests/${contestId}/attempt`);
}
