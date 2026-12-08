'use server';

import { headers } from 'next/headers';
import { redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';

export async function loginWithPassword(
  _prev: { message: string },
  formData: FormData,
): Promise<{ message: string }> {
  const email = String(formData.get('email') ?? '').trim();
  const password = String(formData.get('password') ?? '');
  if (!email || !password) return { message: '이메일과 비밀번호를 넣으세요.' };

  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) return { message: '이메일 또는 비밀번호가 맞지 않습니다.' };
  redirect('/');
}

// 이 앱의 주소(배포 주소). 깃허브 인증 뒤 돌아올 곳을 만들 때 씀.
// Supabase의 Redirect URLs 허용 목록에 있는 주소만 실제로 쓰이므로, Host 헤더를 바꿔도 다른 곳으로 보낼 수 없음
async function siteOrigin(): Promise<string> {
  const h = await headers();
  const host = h.get('x-forwarded-host') ?? h.get('host') ?? 'localhost:3000';
  const proto = h.get('x-forwarded-proto') ?? (host.startsWith('localhost') ? 'http' : 'https');
  return `${proto}://${host}`;
}

export async function loginWithGithub() {
  const supabase = await createClient();
  const { data, error } = await supabase.auth.signInWithOAuth({
    provider: 'github',
    options: { redirectTo: `${await siteOrigin()}/auth/callback` },
  });
  if (error || !data.url) redirect('/login?error=github');
  redirect(data.url);
}
