#!/bin/sh
# Builds a throwaway database and prints the result of each check.
set -e
rm -f demo.db
sqlite3 demo.db < schema.sql
sqlite3 demo.db < sample_data.sql
sqlite3 demo.db < audit_queries.sql
for v in v_possible_duplicates v_large_amounts v_night_activity v_bursts v_round_amounts v_structuring v_daily_totals v_quick_reversals v_dormant_accounts v_pass_through v_velocity_spike v_dormant_reactivated v_reference_reuse v_new_account_large_first v_weekend_large_cash v_overdrawn_accounts; do
  echo "== $v"
  sqlite3 -header -column demo.db "SELECT * FROM $v;"
done
