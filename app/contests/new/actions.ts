'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';
import { blocked } from '@/lib/errors';
import { next, type ActionState } from '@/lib/action-state';
import { parseKstInput } from '@/lib/time';

export async function createContest(prev: ActionState, formData: FormData): Promise<ActionState> {
  const title = String(formData.get('title') ?? '').trim();
  const starts = parseKstInput(formData.get('starts'));
  const ends = parseKstInput(formData.get('ends'));
  if (!title) return next(prev, { ok: false, message: '막힘: 대회 이름을 넣으세요' });
  if (!starts || !ends) return next(prev, { ok: false, message: '막힘: 시각 형식이 맞지 않습니다' });

  const supabase = await createClient();
  // 출제자인지, 시작 시각·길이가 맞는지는 DB 함수가 검사함
  const { data, error } = await supabase.rpc('qz_create_contest', {
    p_title: title,
    p_starts: starts,
    p_ends: ends,
    p_source: '',
  });
  if (error || !data) return next(prev, blocked(error, '대회를 만들지 못했습니다'));
  revalidatePath('/');
  redirect(`/contests/${data as string}`);
}
