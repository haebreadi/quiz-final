'use server';

import { redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';

export async function chooseRole(formData: FormData) {
  const role = formData.get('role');
  if (role !== 'setter' && role !== 'player') redirect('/role');
  const supabase = await createClient();
  // 역할이 이미 있으면 DB 함수가 거부함(공고 2.1)
  await supabase.rpc('qz_choose_role', { p_role: role });
  redirect('/');
}
