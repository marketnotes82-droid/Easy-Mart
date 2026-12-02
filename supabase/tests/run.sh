#!/usr/bin/env bash
# Usage: tests/run.sh [host] [port]   (needs a Postgres where you can create databases)
set -e; cd "$(dirname "$0")/.."; H=${1:-/tmp/pgtest}; PT=${2:-5433}; P="psql -h $H -p $PT -U postgres -v ON_ERROR_STOP=1 -q"
$P -c "drop database if exists em" -c "create database em" 2>&1 | grep -v NOTICE || true
for f in tests/00_supabase_stubs.sql 01_schema.sql 02_functions.sql 03_rls.sql 04_storage.sql 05_seed.sql; do $P -d em -f $f >/dev/null 2>&1 || { echo "LOAD FAILED: $f"; $P -d em -f $f 2>&1 | tail -3; exit 1; }; done
$P -t -A -d em -f tests/rls_tests.sql 2>&1 | grep -E "PASS|FAIL|ERROR|ALL SECURITY" | sed 's/^psql:[^ ]* //'
