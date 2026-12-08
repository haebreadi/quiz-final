import 'server-only';

// 오픈라우터로 문항 초안을 만듦(공고 2.5절). 키는 서버 환경 변수에만 있음
export type Draft = {
  body: string;
  choices: [string, string, string, string];
  correct: number;
  criterion: string;
  evidence: string;
  evidence_source: string;
};

const PROMPT = `너는 4지선다 퀴즈 출제 도우미다. 아래 [자료]만 근거로 문항 초안 3개를 만든다.
규칙:
- 정답은 자료에서 확인할 수 있어야 한다. 자료 밖 지식으로 정답을 정하지 않는다.
- evidence에는 정답의 근거가 되는 문장을 자료에서 글자 하나 바꾸지 말고 그대로 복사한다.
- 선택지 4개는 서로 달라야 한다.
- 본문이나 선택지에 「가장」「최초」「최고」「제일」「최대」「최소」가 들어가면 criterion에 판단 기준(무엇으로 잰 것인지, 언제 기준인지)을 적는다. 아니면 빈 문자열.
- evidence_source에는 자료 안에 출처(기관, 문서, 연도 등)가 적혀 있으면 그것을, 없으면 빈 문자열을 넣는다. 출처를 지어내지 않는다.
- correct는 정답 선택지 번호(1~4)다.
JSON 하나만 출력한다:
{"questions":[{"body":"...","choices":["...","...","...","..."],"correct":1,"criterion":"","evidence":"...","evidence_source":""}]}`;

function str(v: unknown, max: number): string {
  return typeof v === 'string' ? v.trim().slice(0, max) : '';
}

export function parseDrafts(text: string): Draft[] {
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start < 0 || end <= start) return [];
  let json: unknown;
  try {
    json = JSON.parse(text.slice(start, end + 1));
  } catch {
    return [];
  }
  const list = (json as { questions?: unknown })?.questions;
  if (!Array.isArray(list)) return [];
  const out: Draft[] = [];
  for (const q of list.slice(0, 10)) {
    const o = q as Record<string, unknown>;
    const choices = Array.isArray(o.choices) ? o.choices.map((c) => str(c, 300)) : [];
    const correct = Number(o.correct);
    const body = str(o.body, 2000);
    if (!body || choices.length !== 4 || choices.some((c) => !c)) continue;
    if (!Number.isInteger(correct) || correct < 1 || correct > 4) continue;
    out.push({
      body,
      choices: choices as Draft['choices'],
      correct,
      criterion: str(o.criterion, 1000),
      evidence: str(o.evidence, 2000),
      evidence_source: str(o.evidence_source, 1000),
    });
  }
  return out;
}

export async function generateDrafts(source: string): Promise<Draft[]> {
  const key = process.env.OPENROUTER_API_KEY;
  if (!key) throw new Error('OPENROUTER_API_KEY 없음');
  const model = process.env.OPENROUTER_MODEL || 'openai/gpt-4o-mini';

  const res = await fetch('https://openrouter.ai/api/v1/chat/completions', {
    method: 'POST',
    headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      model,
      temperature: 0.3,
      messages: [
        { role: 'system', content: PROMPT },
        { role: 'user', content: `[자료]\n${source.slice(0, 20000)}` },
      ],
    }),
    signal: AbortSignal.timeout(25_000),
  });
  if (!res.ok) throw new Error(`오픈라우터 응답 ${res.status}`);
  const data = (await res.json()) as { choices?: { message?: { content?: string } }[] };
  const drafts = parseDrafts(data.choices?.[0]?.message?.content ?? '');
  if (drafts.length === 0) throw new Error('초안 형식이 맞지 않음');
  return drafts;
}
