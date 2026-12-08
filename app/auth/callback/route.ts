import { NextResponse, type NextRequest } from 'next/server';
import { createClient } from '@/lib/supabase/server';

// 깃허브 인증 뒤 Supabase가 code를 붙여 보내는 곳
export async function GET(request: NextRequest) {
  const { searchParams, origin } = request.nextUrl;
  const code = searchParams.get('code');
  const next = searchParams.get('next') ?? '/';
  // 오픈 리디렉션 방지: 이 사이트 안의 경로만 허용
  // (//evil.com, /\evil.com 거부. 브라우저와 URL 해석기는 탭·줄바꿈을 지우므로 '/\t/evil.com'도
  //  //evil.com이 됨 → 제어 문자·역슬래시가 있으면 거부하고, 해석한 주소의 origin이 같은지도 확인)
  const safeNext = safeLocalPath(next, origin);

  if (code) {
    const supabase = await createClient();
    const { error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) return NextResponse.redirect(new URL(safeNext, origin));
  }
  return NextResponse.redirect(new URL('/login?error=callback', origin));
}

function safeLocalPath(next: string, origin: string): string {
  if (!next.startsWith('/') || /[\u0000-\u001f\u007f\\]/.test(next)) return '/';
  try {
    const u = new URL(next, origin);
    if (u.origin !== origin) return '/';
    return u.pathname + u.search + u.hash;
  } catch {
    return '/';
  }
}
