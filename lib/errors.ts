import 'server-only';

export type ActionResult = { ok: boolean; message: string };

type DbError = { message?: string; code?: string } | null | undefined;

// DB 오류를 화면용 안내로 바꿈. DB 함수는 금지한 요청을 '막힘: ...'으로 거부한다.
// 그 밖의 오류는 내부 정보를 보이지 않고 서버 로그에만 남긴다.
export function blocked(error: DbError, fallback = '처리하지 못했습니다'): ActionResult {
  const msg = error?.message ?? '';
  if (msg.startsWith('막힘')) return { ok: false, message: msg };
  if (error?.code === '42501') return { ok: false, message: '막힘: 권한이 없습니다' };
  if (error?.code === '22P02') return { ok: false, message: '막힘: 잘못된 요청입니다' };
  if (error) console.error('[db]', error.code, msg);
  return { ok: false, message: `막힘: ${fallback}` };
}

export const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isUuid(v: unknown): v is string {
  return typeof v === 'string' && UUID_RE.test(v);
}
