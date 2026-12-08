-- 0002: Supabase가 자동으로 만든 이벤트 트리거 함수 rls_auto_enable()의 외부 실행 권한 회수
-- 발견: Supabase MCP get_advisors(security) — anon_security_definer_function_executable
--   public.rls_auto_enable()이 security definer인데 anon·authenticated가 /rest/v1/rpc/rls_auto_enable 로 실행 가능했음
--   (프로젝트를 만들 때 「Enable RLS on new tables automatically」를 켜서 생긴 함수. 앱 코드가 만든 것이 아님)
-- 조치: 실행 권한만 회수. 이벤트 트리거 ensure_rls는 그대로 동작함(확인: evtenabled = O)
-- 적용: 2026-12-08 Supabase MCP apply_migration
-- 빈 DB(시험용 DB 등)에는 이 함수가 없으므로, 있을 때만 회수함(2026-12-09 rules-reviewer 지적 3번)
do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end $$;
