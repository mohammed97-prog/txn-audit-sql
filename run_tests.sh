#!/bin/sh
# Builds a throwaway database from tests/duplicate_cases.sql and checks that
# v_possible_duplicates flags exactly the pairs it should.
set -e
cd "$(dirname "$0")"
rm -f tests/test.db
sqlite3 tests/test.db < schema.sql
sqlite3 tests/test.db < tests/duplicate_cases.sql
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
  "SELECT account_id || '|' || txn_count || '|' || net FROM v_account_summary WHERE account_id = 900;")
want=$(printf '900|4|20000.0')
if [ "$got" = "$want" ]; then
  echo "account summary ok: $(echo "$got" | tr '\n' ' ')"
else
  echo "account summary FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi
rm -f tests/test.db
