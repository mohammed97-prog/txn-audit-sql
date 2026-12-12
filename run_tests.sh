#!/bin/sh
# Builds a throwaway database from tests/duplicate_cases.sql and checks that
# v_possible_duplicates flags exactly the pairs it should.
set -e
cd "$(dirname "$0")"
rm -f tests/test.db
sqlite3 tests/test.db < schema.sql
sqlite3 tests/test.db < tests/duplicate_cases.sql
sqlite3 tests/test.db < tests/overdraft_cases.sql
sqlite3 tests/test.db < audit_queries.sql
got=$(sqlite3 tests/test.db \
  "SELECT duplicate_of || '|' || txn_id FROM v_possible_duplicates ORDER BY 1;")
want=$(printf '1|2\n3|4')
if [ "$got" = "$want" ]; then
  echo "duplicates ok: $(echo "$got" | tr '\n' ' ')"
else
  echo "duplicates FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_date || '|' || closing_balance FROM v_overdrawn_accounts ORDER BY 1;")
want=$(printf '911|2026-11-20|-800.0')
if [ "$got" = "$want" ]; then
  echo "overdrawn ok: $(echo "$got" | tr '\n' ' ')"
  rm -f tests/test.db
else
  echo "overdrawn FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi
