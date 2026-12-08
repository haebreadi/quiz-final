import { NextResponse, type NextRequest } from 'next/server';
import { createClient } from '@/lib/supabase/server';

// 깃허브 인증 뒤 Supabase가 code를 붙여 보내는 곳
export async function GET(request: NextRequest) {
  const { searchParams, origin } = request.nextUrl;
  const code = searchParams.get('code');
  const next = searchParams.get('next') ?? '/';
  // 오픈 리디렉션 방지: 이 사이트 안의 경로만 허용(//evil.com, /\evil.com 거부)
  const safeNext = /^\/(?![/\\])/.test(next) ? next : '/';

  if (code) {
    const supabase = await createClient();
    const { error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) return NextResponse.redirect(new URL(safeNext, origin));
  }
  return NextResponse.redirect(new URL('/login?error=callback', origin));
}
