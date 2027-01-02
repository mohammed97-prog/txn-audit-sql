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
got=$(sqlite3 tests/test.db \
  "SELECT channel || '|' || txn_count || '|' || money_in || '|' || net FROM v_channel_mix WHERE account_id = 900;")
want=$(printf 'BRANCH|4|20000.0|20000.0')
if [ "$got" = "$want" ]; then
  echo "channel mix ok: $got"
else
  echo "channel mix FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT COUNT(*) || '|' || GROUP_CONCAT(channel) FROM v_channel_mix WHERE account_id = 901;")
want=$(printf '2|BRANCH,ONLINE')
if [ "$got" = "$want" ]; then
  echo "channel mix splits by channel ok: $got"
else
  echo "channel mix split FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db "SELECT COUNT(*) FROM v_missing_reference;")
want=$(printf '6')
if [ "$got" = "$want" ]; then
  echo "missing reference ok: $got rows"
else
  echo "missing reference FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT COUNT(*) FROM v_missing_reference WHERE channel = 'ONLINE';")
want=$(printf '0')
if [ "$got" = "$want" ]; then
  echo "online rows left out of missing reference ok"
else
  echo "missing reference channel filter FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_count || '|' || cash_count || '|' || cash_percent FROM v_cash_heavy_account WHERE account_id = 900;")
want=$(printf '900|4|4|100.0')
if [ "$got" = "$want" ]; then
  echo "cash heavy ok: $got"
else
  echo "cash heavy FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT txn_id || '|' || account_id FROM v_branch_night_cash;")
want=$(printf '11|904')
if [ "$got" = "$want" ]; then
  echo "branch night cash ok: $got"
else
  echo "branch night cash FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_day || '|' || net || '|' || account_avg_abs_net FROM v_daily_net_swing;")
want=$(printf '905|2026-11-06|20000.0|3416.67')
if [ "$got" = "$want" ]; then
  echo "daily net swing ok: $got"
else
  echo "daily net swing FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_day || '|' || amount FROM v_cash_split_channels;")
want=$(printf '906|2026-11-22|3000.0')
if [ "$got" = "$want" ]; then
  echo "cash split channels ok: $got"
else
  echo "cash split channels FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_day || '|' || postings || '|' || total FROM v_small_cash_same_day;")
want=$(printf '915|2026-12-01|3|2730.0')
if [ "$got" = "$want" ]; then
  echo "small cash same day ok: $got"
else
  echo "small cash same day FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_minute || '|' || channels || '|' || postings FROM v_multiple_channels_same_minute;")
want=$(printf '914|2026-11-30 12:00|2|2')
if [ "$got" = "$want" ]; then
  echo "multiple channels ok: $got"
else
  echo "multiple channels FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT reference || '|' || postings || '|' || net FROM v_reference_reused_same_account WHERE account_id = 913;")
want=$(printf 'R9801|2|950.0')
if [ "$got" = "$want" ]; then
  echo "reference reused ok: $got"
else
  echo "reference reused FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT txn_id || '|' || account_id || '|' || amount FROM v_weekend_online_large;")
want=$(printf '30|912|6000.0')
if [ "$got" = "$want" ]; then
  echo "weekend online large ok: $got"
else
  echo "weekend online large FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || first_id || '|' || amount || '|' || reversal_id || '|' || hours_between FROM v_large_reversal;")
want=$(printf '910|26|8000.0|27|6.0')
if [ "$got" = "$want" ]; then
  echo "large reversal ok: $got"
else
  echo "large reversal FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_day || '|' || quiet_days || '|' || postings || '|' || net FROM v_dormant_then_split;")
want=$(printf '909|2026-11-25|177|3|600.0')
if [ "$got" = "$want" ]; then
  echo "dormant then split ok: $got"
else
  echo "dormant then split FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_day || '|' || amount || '|' || postings || '|' || references_used FROM v_same_day_same_amount WHERE account_id = 906;")
want=$(printf '906|2026-11-22|3000.0|2|2')
if [ "$got" = "$want" ]; then
  echo "same day same amount ok: $got"
else
  echo "same day same amount FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT txn_day || '|' || amount || '|' || account_count FROM v_same_amount_across_accounts;")
want=$(printf '2026-11-23|1500.0|2')
if [ "$got" = "$want" ]; then
  echo "same amount across accounts ok: $got"
else
  echo "same amount across accounts FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT txn_id || '|' || account_id || '|' || amount FROM v_large_round_amount WHERE account_id = 916;")
want=$(printf '39|916|7000.0')
if [ "$got" = "$want" ]; then
  echo "large round amount ok: $got"
else
  echo "large round amount FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || txn_day || '|' || amount || '|' || first_channel || '|' || second_channel FROM v_two_channels_same_amount_same_day WHERE account_id = 917;")
want=$(printf '917|2026-12-03|1250.0|CARD|ONLINE')
if [ "$got" = "$want" ]; then
  echo "two channels same amount ok: $got"
else
  echo "two channels same amount FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT reference || '|' || accounts || '|' || postings FROM v_reference_across_accounts WHERE reference = 'R9941';")
want=$(printf 'R9941|2|2')
if [ "$got" = "$want" ]; then
  echo "reference across accounts ok: $got"
else
  echo "reference across accounts FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT txn_id || '|' || account_id || '|' || amount FROM v_after_hours_branch WHERE account_id = 920;")
want=$(printf '45|920|800.0')
if [ "$got" = "$want" ]; then
  echo "after hours branch ok: $got"
else
  echo "after hours branch FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || amount || '|' || first_txn || '|' || second_txn FROM v_duplicate_within_minutes WHERE account_id = 921;")
want=$(printf '921|300.0|46|47')
if [ "$got" = "$want" ]; then
  echo "duplicate within minutes ok: $got"
else
  echo "duplicate within minutes FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

got=$(sqlite3 tests/test.db \
  "SELECT account_id || '|' || days_quiet || '|' || postings_after FROM v_dormant_then_back WHERE account_id = 922;")
want=$(printf '922|66|2')
if [ "$got" = "$want" ]; then
  echo "dormant then back ok: $got"
else
  echo "dormant then back FAILED"
  echo "expected: $want"
  echo "got: $got"
  rm -f tests/test.db
  exit 1
fi

rm -f tests/test.db
