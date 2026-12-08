// 시각 칸은 한국 시각(공고 2.6.10). Vercel 서버는 UTC로 돌기 때문에 오프셋을 직접 붙여 읽는다.
//   datetime-local: 2026-12-15T09:00            → +09:00을 붙임
//   글 칸:          2026-12-15T09:00:00+09:00    → 그대로 읽음
const LOCAL = /^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}(?::\d{2}(?:\.\d{1,3})?)?)$/;
const WITH_OFFSET = /^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}(?::\d{2}(?:\.\d{1,3})?)?)(Z|[+-]\d{2}:?\d{2})$/;

export function parseKstInput(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const s = value.trim();
  let iso: string | null = null;
  const local = LOCAL.exec(s);
  if (local) {
    iso = `${local[1]}T${local[2]}+09:00`;
  } else {
    const off = WITH_OFFSET.exec(s);
    if (off) {
      const zone = off[3] === 'Z' ? 'Z' : off[3].replace(/^([+-]\d{2})(\d{2})$/, '$1:$2');
      iso = `${off[1]}T${off[2]}${zone}`;
    }
  }
  if (!iso) return null;
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

const fmt = new Intl.DateTimeFormat('ko-KR', {
  timeZone: 'Asia/Seoul',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  second: '2-digit',
  hour12: false,
});

export function formatKst(iso: string | null | undefined): string {
  if (!iso) return '-';
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? '-' : `${fmt.format(d)} (한국 시각)`;
}

// datetime-local 칸에 넣을 한국 시각 문자열(YYYY-MM-DDTHH:mm)
export function toKstInput(iso: string | Date): string {
  const t = typeof iso === 'string' ? new Date(iso).getTime() : iso.getTime();
  return new Date(t + 9 * 3600 * 1000).toISOString().slice(0, 16);
}

export type ContestStatus = 'upcoming' | 'running' | 'ended';

export function contestStatus(startsAt: string, endsAt: string, now: string): ContestStatus {
  const n = new Date(now).getTime();
  if (n < new Date(startsAt).getTime()) return 'upcoming';
  if (n < new Date(endsAt).getTime()) return 'running';
  return 'ended';
}

export const STATUS_LABEL: Record<ContestStatus, string> = {
  upcoming: '시작 전',
  running: '진행 중',
  ended: '끝남',
};
