// 직접 요청 시험(docs/TEST-PLAN.md 3절 H 항목): 배포한 Supabase에 publishable 키로 금지한 요청을 보내 막히는지 봄
// 화면을 거치지 않고 REST·RPC를 바로 부르므로, 화면에서 숨긴 것과 상관없이 DB가 막는지 확인함
//
// 사용(비밀번호는 명령줄에만 넣고 파일에 적지 않음):
//   SUPABASE_URL=https://xxx.supabase.co SUPABASE_KEY=sb_publishable_... \
//   PW_SETTER1=... PW_SETTER2=... PW_PLAYER1=... PW_PLAYER2=... node tests/attack.mjs
// 출력 원문을 그대로 보고서 증거로 씀(같은 터미널에서 git log -1 --oneline도 함께)
//
// 이 시험은 읽기와 「막혀야 하는」 쓰기만 보냄. 막히지 않으면 데이터가 바뀔 수 있으니 FAIL이 나오면 바로 알릴 것
import { createClient } from '@supabase/supabase-js';

const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_KEY;
if (!url || !key) {
  console.error('SUPABASE_URL, SUPABASE_KEY 환경 변수가 필요함');
  process.exit(2);
}
const EMAIL = (k) => `haewoong150+${k}@gmail.com`;
const results = [];
const client = () => createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });

async function login(who) {
  const pw = process.env[`PW_${who.toUpperCase()}`];
  if (!pw) return null;
  const c = client();
  const { error } = await c.auth.signInWithPassword({ email: EMAIL(who), password: pw });
  if (error) {
    console.log(`(로그인 실패: ${who} — ${error.message})`);
    return null;
  }
  return c;
}

function isBlocked(res) {
  const e = res?.error;
  if (!e) return false;
  return e.code === '42501' || /^막힘/.test(e.message ?? '') || /permission denied/i.test(e.message ?? '');
}

async function expectBlocked(label, fn) {
  try {
    const res = await fn();
    const ok = isBlocked(res);
    results.push([ok, label, ok ? `${res.error.code} ${res.error.message}` : `막히지 않음: ${JSON.stringify(res?.data)?.slice(0, 120)}`]);
  } catch (e) {
    results.push([false, label, `예외 ${e.message}`]);
  }
}
function check(label, cond, detail = '') {
  results.push([!!cond, label, detail]);
}

const anon = client();

// ── 외부인 ──
for (const t of ['qz_profiles', 'qz_contests', 'qz_questions', 'qz_attempts', 'qz_responses']) {
  await expectBlocked(`H1 외부인 ${t} 직접 읽기`, () => anon.from(t).select('*').limit(1));
}
await expectBlocked('H5 외부인 qz_me', () => anon.rpc('qz_me'));
await expectBlocked('H5 외부인 qz_create_contest', () =>
  anon.rpc('qz_create_contest', { p_title: 'x', p_starts: new Date(Date.now() + 3.6e6).toISOString(), p_ends: new Date(Date.now() + 7.2e6).toISOString() }),
);
const list = await anon.rpc('qz_list_contests');
check('B6 외부인 대회 목록', !list.error, list.error?.message ?? `${list.data?.length}개`);
const contestIds = (list.data ?? []).map((c) => c.id);
const sample = contestIds[0];
if (sample) {
  const info = await anon.rpc('qz_get_contest', { p_contest: sample });
  check('외부인 대회 정보에 자료·정답 없음', !info.error && info.data?.source_text == null && !JSON.stringify(info.data).includes('correct'));
  const board = await anon.rpc('qz_leaderboard', { p_contest: sample });
  check('N3 순위표에 이메일 없음', !board.error && !JSON.stringify(board.data).includes('@'));
  await expectBlocked('H5 외부인 qz_setter_questions', () => anon.rpc('qz_setter_questions', { p_contest: sample }));
  await expectBlocked('H5 외부인 qz_get_attempt', () => anon.rpc('qz_get_attempt', { p_contest: sample }));
}

// ── 응시자1 ──
const p1 = await login('player1');
if (p1) {
  await expectBlocked('H2 응시자 correct_choice 직접 읽기', () => p1.from('qz_questions').select('correct_choice').limit(1));
  await expectBlocked('R20 응시자 역할 직접 수정', () => p1.from('qz_profiles').update({ role: 'setter' }).neq('role', 'x'));
  await expectBlocked('R1 응시자 qz_choose_role', () => p1.rpc('qz_choose_role', { p_role: 'setter' }));
  await expectBlocked('H3 응시자 점수 직접 수정', () => p1.from('qz_attempts').update({ score: 99 }).neq('score', -1));
  await expectBlocked('R3 응시자 대회 개최', () =>
    p1.rpc('qz_create_contest', { p_title: 'x', p_starts: new Date(Date.now() + 3.6e6).toISOString(), p_ends: new Date(Date.now() + 7.2e6).toISOString() }),
  );
  if (sample) {
    await expectBlocked('응시자 qz_setter_questions', () => p1.rpc('qz_setter_questions', { p_contest: sample }));
    await expectBlocked('응시자 qz_attempt_list', () => p1.rpc('qz_attempt_list', { p_contest: sample }));
  }
  // 응시자1의 응시 id로 응시자2가 요청
  let p1Attempt = null;
  for (const id of contestIds) {
    const a = await p1.rpc('qz_get_attempt', { p_contest: id });
    if (a.data?.attempt_id) {
      p1Attempt = a.data;
      check('H6 응시 자료에 정답 열 없음', !JSON.stringify(a.data).includes('correct'));
      break;
    }
  }
  const p2 = await login('player2');
  if (p2 && p1Attempt) {
    await expectBlocked('R18 남의 응시 제출', () => p2.rpc('qz_submit', { p_attempt: p1Attempt.attempt_id, p_answers: {} }));
    await expectBlocked('H4 남의 응시 이탈 기록', () => p2.rpc('qz_record_leave', { p_attempt: p1Attempt.attempt_id }));
  } else {
    console.log('(응시자1의 응시가 없거나 응시자2 비밀번호가 없어 R18·H4는 건너뜀)');
  }
}

// ── 출제자2가 출제자1의 대회를 건드림 ──
const s1 = await login('setter1');
const s2 = await login('setter2');
if (s1 && s2) {
  const mine = [];
  for (const id of contestIds) {
    const r = await s1.rpc('qz_get_contest', { p_contest: id });
    if (r.data?.is_owner) mine.push(id);
  }
  if (mine[0]) {
    const qs = await s1.rpc('qz_setter_questions', { p_contest: mine[0] });
    await expectBlocked('R4 출제자2가 출제자1 대회에 문항 추가', () =>
      s2.rpc('qz_add_question', { p_contest: mine[0], p_body: 'x', p_choices: ['a', 'b', 'c', 'd'], p_correct: 1 }),
    );
    await expectBlocked('R4 출제자2가 출제자1 대회 정답 보기', () => s2.rpc('qz_setter_questions', { p_contest: mine[0] }));
    const qid = qs.data?.[0]?.id;
    if (qid) {
      await expectBlocked('R4 출제자2가 출제자1 문항 승인 취소', () => s2.rpc('qz_unapprove_question', { p_question: qid }));
      await expectBlocked('R4 출제자2가 출제자1 문항 삭제', () => s2.rpc('qz_delete_question', { p_question: qid }));
    }
  } else {
    console.log('(출제자1의 대회가 없어 R4는 건너뜀)');
  }
}

let fail = 0;
for (const [ok, label, detail] of results) {
  if (!ok) fail++;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${label}${detail ? `  — ${detail}` : ''}`);
}
console.log(`\n합계 PASS ${results.length - fail} / FAIL ${fail}`);
process.exit(fail ? 1 : 0);
