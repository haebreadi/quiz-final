import 'server-only';
import { cache } from 'react';
import { createClient } from './supabase/server';

export type Role = 'setter' | 'player' | null;
export type Viewer = { userId: string; displayName: string; role: Role } | null;

// 지금 요청의 사용자와 프로필(역할). 로그인하지 않았으면 null
export const getViewer = cache(async (): Promise<Viewer> => {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return null;
  const { data, error } = await supabase.rpc('qz_me');
  if (error || !data) return null;
  return { userId: data.user_id, displayName: data.display_name, role: data.role ?? null };
});
