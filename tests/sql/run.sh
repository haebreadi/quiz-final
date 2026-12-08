#!/usr/bin/env bash
# 로컬 Postgres에서 마이그레이션과 규칙 시험을 실행함
# 사용: PGHOST=/tmp PGPORT=54329 PGUSER=postgres bash tests/sql/run.sh
# 시험용 DB(qz_test)를 새로 만들어 쓰므로 Supabase 배포 DB에는 영향이 없음
set -euo pipefail
cd "$(dirname "$0")/../.."
DB=qz_test
psql -v ON_ERROR_STOP=1 -q -d postgres -c "drop database if exists $DB" -c "create database $DB"
psql -v ON_ERROR_STOP=1 -q -d $DB -f tests/sql/00_supabase_stub.sql
for f in db/migrations/*.sql; do
  psql -v ON_ERROR_STOP=1 -q -d $DB -f "$f"
done
psql -v ON_ERROR_STOP=1 -q -d $DB -f tests/sql/10_rules.sql
