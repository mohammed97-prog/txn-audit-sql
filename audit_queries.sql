-- Suspicious transaction checks. Written to run on SQLite and, with small
-- date-function changes, on Oracle or PostgreSQL.

-- 1. Possible duplicates: same account, amount and reference within 5 minutes
-- Two rows are a possible duplicate when they hit the same account for the
-- same amount on the same channel within five minutes, and either carry the
-- same reference or both carry none. An empty reference cannot identify a
-- transaction, so it is never compared as if it could; those rows are matched
-- on the account, amount, channel and time instead of being dropped.
CREATE VIEW v_possible_duplicates AS
SELECT a.txn_id, b.txn_id AS duplicate_of, a.account_id, a.amount,
       a.channel, a.reference
FROM transactions a
JOIN transactions b
  ON a.account_id = b.account_id
 AND a.amount = b.amount
 AND a.channel = b.channel
 AND a.txn_id > b.txn_id
 AND (julianday(a.txn_time) - julianday(b.txn_time)) * 1440 <= 5
 AND ((a.reference IS NOT NULL AND b.reference IS NOT NULL
       AND a.reference = b.reference)
   OR (a.reference IS NULL AND b.reference IS NULL));

-- 2. Large amounts: more than 3x the average absolute amount of the account
CREATE VIEW v_large_amounts AS
SELECT t.txn_id, t.account_id, t.amount
FROM transactions t
JOIN (
  SELECT account_id, AVG(ABS(amount)) AS avg_amt
  FROM transactions
  GROUP BY account_id
) s ON s.account_id = t.account_id
WHERE ABS(t.amount) > 3 * s.avg_amt
  AND (SELECT COUNT(*) FROM transactions x WHERE x.account_id = t.account_id) > 1
UNION
SELECT txn_id, account_id, amount FROM transactions WHERE ABS(amount) >= 10000;

-- 3. Night activity: online or ATM transactions between 00:00 and 05:00
CREATE VIEW v_night_activity AS
SELECT txn_id, account_id, txn_time, amount, channel
FROM transactions
WHERE channel IN ('ONLINE', 'ATM')
  AND CAST(strftime('%H', txn_time) AS INTEGER) < 5;

-- 4. Burst activity: 5 or more transactions by one account within one hour
CREATE VIEW v_bursts AS
SELECT account_id,
       strftime('%Y-%m-%d %H', txn_time) AS hour_bucket,
       COUNT(*) AS txn_count,
       SUM(amount) AS total_amount
FROM transactions
GROUP BY account_id, hour_bucket
HAVING COUNT(*) >= 5;

-- 5. Round amounts: exact multiples of 1000 at 10000 or above, a common
-- pattern in splitting or layering
CREATE VIEW v_round_amounts AS
SELECT txn_id, account_id, txn_time, amount, channel
FROM transactions
WHERE ABS(amount) >= 10000
  AND ABS(amount) % 1000 = 0;

-- 6. Structuring: three or more cash or branch deposits below the 10000
-- reporting threshold by one account on the same day, adding up to 10000
-- or more
CREATE VIEW v_structuring AS
SELECT account_id,
       substr(txn_time, 1, 10) AS txn_date,
       COUNT(*) AS deposit_count,
       SUM(amount) AS total_amount
FROM transactions
WHERE channel IN ('BRANCH', 'ATM')
  AND amount BETWEEN 1000 AND 9999.99
GROUP BY account_id, txn_date
HAVING COUNT(*) >= 3
   AND SUM(amount) >= 10000;

-- 7. Daily totals per account: money in, money out and count. Not an alert
-- by itself, it is the base for reviewing a flagged account day by day.
CREATE VIEW v_daily_totals AS
SELECT account_id,
       substr(txn_time, 1, 10) AS txn_date,
       COUNT(*) AS txn_count,
       SUM(CASE WHEN amount > 0 THEN amount ELSE 0 END) AS total_in,
       SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END) AS total_out
FROM transactions
GROUP BY account_id, txn_date;

-- 8. Quick reversals: an amount followed by the same amount with the opposite
-- sign on the same account within 60 minutes. Often a mistake, sometimes
-- a way to move value through an account.
CREATE VIEW v_quick_reversals AS
SELECT b.txn_id AS first_txn, a.txn_id AS reversing_txn, a.account_id,
       b.amount AS first_amount, a.amount AS reversing_amount, a.txn_time
FROM transactions a
JOIN transactions b
  ON a.account_id = b.account_id
 AND a.amount = -b.amount
 AND a.txn_id > b.txn_id
 AND (julianday(a.txn_time) - julianday(b.txn_time)) * 1440 BETWEEN 0 AND 60;

-- 9. Dormant accounts: no transaction in the last 90 days, measured from the
-- latest transaction in the table. Dormancy drives reactivation campaigns and
-- the fee rules on inactive accounts.
CREATE VIEW v_dormant_accounts AS
SELECT account_id,
       MAX(txn_time) AS last_txn,
       COUNT(*) AS txn_count,
       CAST(julianday((SELECT MAX(txn_time) FROM transactions))
            - julianday(MAX(txn_time)) AS INTEGER) AS days_since_last
FROM transactions
GROUP BY account_id
HAVING julianday((SELECT MAX(txn_time) FROM transactions))
       - julianday(MAX(txn_time)) >= 90;

-- 10. Pass-through accounts: money in and out of the same account on one day,
-- with at least 90% of what came in leaving again, on 5000 or more. A trading
-- or payroll account does this every day, so the row is a prompt to look at
-- the customer, not a finding by itself.
CREATE VIEW v_pass_through AS
SELECT account_id,
       txn_date,
       txn_count,
       total_in,
       total_out,
       ROUND(total_out / total_in, 2) AS out_in_ratio
FROM v_daily_totals
WHERE total_in >= 5000
  AND total_out >= 0.9 * total_in;

-- 11. Velocity spike: a day with 4 or more transactions on an account that
-- normally sees far fewer, at least 3x its own average daily count. Account
-- takeover and card testing both show up as a sudden run of small movements.
CREATE VIEW v_velocity_spike AS
SELECT d.account_id,
       d.txn_date,
       d.txn_count,
       ROUND(a.avg_daily_count, 2) AS avg_daily_count
FROM v_daily_totals d
JOIN (
  SELECT account_id, AVG(txn_count) AS avg_daily_count
  FROM v_daily_totals
  GROUP BY account_id
) a ON a.account_id = d.account_id
WHERE d.txn_count >= 4
  AND d.txn_count >= 3 * a.avg_daily_count;

-- 12. Dormant account reactivated: 5,000 or more moving on an account that
-- had no transaction for 90 days before it. A reactivated account that suddenly
-- carries a large amount is worth a call to the customer, because dormant
-- accounts are the ones most often taken over and used as a way in.
CREATE VIEW v_dormant_reactivated AS
WITH ordered AS (
  SELECT txn_id,
         account_id,
         txn_time,
         amount,
         channel,
         LAG(txn_time) OVER (
           PARTITION BY account_id ORDER BY txn_time, txn_id
         ) AS prev_time
  FROM transactions
)
SELECT account_id,
       txn_time,
       amount,
       channel,
       prev_time,
       CAST(julianday(txn_time) - julianday(prev_time) AS INTEGER)
         AS days_since_previous
FROM ordered
WHERE prev_time IS NOT NULL
  AND julianday(txn_time) - julianday(prev_time) >= 90
  AND amount >= 5000;

-- 13. Reference reused across accounts: the same reference on transactions in
-- more than one account. A reference should identify one instruction, so the
-- same one on two accounts usually means a posting was duplicated or a
-- reference was copied during a migration.
CREATE VIEW v_reference_reuse AS
SELECT reference,
       COUNT(DISTINCT account_id) AS accounts,
       COUNT(*)                   AS txn_count,
       MIN(txn_time)              AS first_seen,
       MAX(txn_time)              AS last_seen
FROM transactions
WHERE reference IS NOT NULL
  AND TRIM(reference) <> ''
GROUP BY reference
HAVING COUNT(DISTINCT account_id) > 1;

-- 14. A large first transaction: the account's very first transaction is
-- 5,000 or more. A new account that opens with a large amount, rather than
-- building up to it, is one of the patterns a review looks at first, and the
-- account average checks cannot see it because there is no history yet.
CREATE VIEW v_new_account_large_first AS
WITH ranked AS (
  SELECT txn_id,
         account_id,
         txn_time,
         amount,
         channel,
         ROW_NUMBER() OVER (
           PARTITION BY account_id ORDER BY txn_time, txn_id
         ) AS seq
  FROM transactions
)
SELECT txn_id, account_id, txn_time, amount, channel
FROM ranked
WHERE seq = 1
  AND ABS(amount) >= 5000;

-- 15. Large cash on a weekend: 5,000 or more through a branch or an ATM on a
-- Saturday or a Sunday. A branch that is shut cannot have taken a counter
-- deposit, so a weekend branch entry is either a mis-dated posting or an
-- entry made outside the branch's own rules.
CREATE VIEW v_weekend_large_cash AS
SELECT txn_id, account_id, txn_time, amount, channel
FROM transactions
WHERE channel IN ('BRANCH', 'ATM')
  AND ABS(amount) >= 5000
  AND strftime('%w', txn_time) IN ('0', '6');

-- One line per account: how many transactions, the first and last date, money
-- in, money out and the net movement. Not a flag itself, but the first thing a
-- reviewer opens when one account shows up in three other views.
CREATE VIEW v_account_summary AS
SELECT account_id,
       COUNT(*) AS txn_count,
       MIN(txn_time) AS first_txn,
       MAX(txn_time) AS last_txn,
       SUM(CASE WHEN amount > 0 THEN amount ELSE 0 END) AS money_in,
       SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END) AS money_out,
       SUM(amount) AS net
  FROM transactions
 GROUP BY account_id
 ORDER BY account_id;

-- Where the money moves: per account and channel, how many transactions, how
-- much came in, how much went out and the net. A summary, not a flag, for
-- reading an account's behaviour by channel before trusting a single view
CREATE VIEW v_channel_mix AS
SELECT account_id,
       channel,
       COUNT(*) AS txn_count,
       SUM(CASE WHEN amount > 0 THEN amount ELSE 0 END) AS money_in,
       SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END) AS money_out,
       SUM(amount) AS net
  FROM transactions
 GROUP BY account_id, channel
 ORDER BY account_id, channel;

-- Cash and counter work with no reference on it: a branch or ATM transaction
-- that carries no reference cannot be traced back to a receipt or a slip, so
-- the row is flagged for the branch to supply one. Online and POS rows are
-- left out, they carry their own reference from the network
CREATE VIEW v_missing_reference AS
SELECT txn_id,
       account_id,
       txn_time,
       amount,
       channel
  FROM transactions
 WHERE channel IN ('ATM', 'BRANCH')
   AND (reference IS NULL OR TRIM(reference) = '')
 ORDER BY account_id, txn_time;

-- Accounts that work almost entirely in cash or over the counter: at least
-- three transactions, and four fifths of them at an ATM or a branch. A salary
-- account suddenly behaving like this is worth a look; a trader's account
-- behaving like this is normal, which is why it is a summary to read next to
-- the account, not a verdict
CREATE VIEW v_cash_heavy_account AS
SELECT account_id,
       COUNT(*) AS txn_count,
       SUM(CASE WHEN channel IN ('ATM', 'BRANCH') THEN 1 ELSE 0 END) AS cash_count,
       ROUND(100.0 * SUM(CASE WHEN channel IN ('ATM', 'BRANCH') THEN 1 ELSE 0 END)
             / COUNT(*), 1) AS cash_percent,
       SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END) AS money_out
  FROM transactions
 GROUP BY account_id
HAVING COUNT(*) >= 3
   AND SUM(CASE WHEN channel IN ('ATM', 'BRANCH') THEN 1 ELSE 0 END) * 10
       >= COUNT(*) * 8
 ORDER BY cash_percent DESC, account_id;

-- Counter transactions outside branch hours: a branch is closed at night, so
-- a BRANCH transaction between 22:00 and 05:59 is either a posting keyed with
-- the wrong channel or something to explain. ATM and online rows are left out,
-- they are meant to work at night
CREATE VIEW v_branch_night_cash AS
SELECT txn_id,
       account_id,
       txn_time,
       amount,
       reference
  FROM transactions
 WHERE channel = 'BRANCH'
   AND (CAST(substr(txn_time, 12, 2) AS INTEGER) >= 22
        OR CAST(substr(txn_time, 12, 2) AS INTEGER) < 6)
 ORDER BY txn_time, txn_id;

-- Days where an account moved far more than it usually does: the day's net
-- movement is at least three times the account's average daily movement, and
-- the day itself moves 5,000 or more. The average is taken over the days the
-- account was actually used, so a quiet account with one busy day stands out
-- rather than being averaged into nothing
CREATE VIEW v_daily_net_swing AS
SELECT d.account_id,
       d.txn_day,
       d.txn_count,
       d.net,
       ROUND(a.avg_abs_net, 2) AS account_avg_abs_net
  FROM (
    SELECT account_id,
           substr(txn_time, 1, 10) AS txn_day,
           COUNT(*) AS txn_count,
           SUM(amount) AS net
      FROM transactions
     GROUP BY account_id, substr(txn_time, 1, 10)
  ) d
  JOIN (
    SELECT account_id, AVG(ABS(net)) AS avg_abs_net
      FROM (
        SELECT account_id,
               substr(txn_time, 1, 10) AS txn_day,
               SUM(amount) AS net
          FROM transactions
         GROUP BY account_id, substr(txn_time, 1, 10)
      )
     GROUP BY account_id
  ) a ON a.account_id = d.account_id
 WHERE ABS(d.net) >= 5000
   AND ABS(d.net) >= 3 * a.avg_abs_net
 ORDER BY ABS(d.net) DESC, d.account_id, d.txn_day;

-- The same amount through an ATM and over the counter on one day: cash split
-- across two channels is either a customer working around a limit or a
-- posting keyed twice, and the row is worth reading either way. POS and
-- online are left out, they are not cash
CREATE VIEW v_cash_split_channels AS
SELECT a.account_id,
       a.txn_day,
       a.amount,
       a.txn_time AS atm_time,
       b.txn_time AS branch_time
  FROM (
    SELECT account_id, substr(txn_time, 1, 10) AS txn_day, amount, txn_time
      FROM transactions
     WHERE channel = 'ATM'
  ) a
  JOIN (
    SELECT account_id, substr(txn_time, 1, 10) AS txn_day, amount, txn_time
      FROM transactions
     WHERE channel = 'BRANCH'
  ) b
    ON b.account_id = a.account_id
   AND b.txn_day = a.txn_day
   AND b.amount = a.amount
 ORDER BY a.account_id, a.txn_day, a.amount;

-- The same amount at two or more accounts on one day, at 1,000 or above: a
-- round figure repeated across accounts on the same day is worth reading,
-- because it can be one payment split across accounts, or money moving
-- through several hands at once
CREATE VIEW v_same_amount_across_accounts AS
SELECT substr(txn_time, 1, 10) AS txn_day,
       amount,
       COUNT(DISTINCT account_id) AS account_count,
       GROUP_CONCAT(DISTINCT account_id) AS accounts
  FROM transactions
 GROUP BY substr(txn_time, 1, 10), amount
HAVING COUNT(DISTINCT account_id) >= 2
   AND ABS(amount) >= 1000
 ORDER BY account_count DESC, ABS(amount) DESC, txn_day;

-- 24. The same amount moving on one account more than once on the same day
-- under different references. The duplicate check catches a posting that
-- repeated its reference; this one catches the same figure posted twice as two
-- separate payments, which a customer then disputes.
CREATE VIEW v_same_day_same_amount AS
SELECT account_id,
       substr(txn_time, 1, 10) AS txn_day,
       amount,
       COUNT(*)                   AS postings,
       COUNT(DISTINCT reference)  AS references_used,
       MIN(txn_time)              AS first_time,
       MAX(txn_time)              AS last_time,
       GROUP_CONCAT(txn_id)       AS txn_ids
FROM transactions
WHERE amount <> 0
GROUP BY account_id, substr(txn_time, 1, 10), amount
HAVING COUNT(*) > 1
   AND COUNT(DISTINCT reference) > 1
ORDER BY account_id, txn_day;

-- 25. An account that sat still for 90 days or more and then moved three or
-- more times in one day. The dormant and reactivated view catches one large
-- posting waking an account; this catches a quiet account coming back to life
-- with a burst, which is how a bought or borrowed account is usually used.
CREATE VIEW v_dormant_then_split AS
WITH marked AS (
  SELECT txn_id,
         account_id,
         txn_time,
         amount,
         LAG(txn_time) OVER (PARTITION BY account_id ORDER BY txn_time) AS previous_time
  FROM transactions
),
revived AS (
  SELECT account_id,
         substr(txn_time, 1, 10) AS txn_day,
         CAST(julianday(txn_time) - julianday(previous_time) AS INTEGER) AS quiet_days
  FROM marked
  WHERE previous_time IS NOT NULL
    AND julianday(txn_time) - julianday(previous_time) >= 90
),
day_totals AS (
  SELECT account_id,
         substr(txn_time, 1, 10) AS txn_day,
         COUNT(*)   AS postings,
         SUM(amount) AS net
  FROM transactions
  GROUP BY account_id, substr(txn_time, 1, 10)
)
SELECT r.account_id,
       r.txn_day,
       r.quiet_days,
       d.postings,
       d.net
FROM revived r
JOIN day_totals d
  ON d.account_id = r.account_id AND d.txn_day = r.txn_day
WHERE d.postings >= 3
ORDER BY r.account_id, r.txn_day;

-- 26. A large amount that came straight back out with the opposite sign
-- within a day. The quick reversal check looks at an hour, which is where a
-- mistyped posting is corrected; this looks at a day, which is where a payment
-- is recalled, a salary pulled back, or a transfer undone after it was seen.
CREATE VIEW v_large_reversal AS
SELECT a.account_id,
       a.txn_id        AS first_id,
       a.amount,
       a.txn_time      AS first_time,
       b.txn_id        AS reversal_id,
       b.txn_time      AS reversal_time,
       ROUND((julianday(b.txn_time) - julianday(a.txn_time)) * 24, 1) AS hours_between
FROM transactions a
JOIN transactions b
  ON b.account_id = a.account_id
 AND b.amount = -a.amount
 AND b.txn_time > a.txn_time
 AND julianday(b.txn_time) - julianday(a.txn_time) <= 1
WHERE ABS(a.amount) >= 5000
ORDER BY a.account_id, a.txn_time;

-- 27. 5,000 or more moving online or by card at the weekend. The weekend cash
-- view watches the counter and the ATM, where a branch being shut makes a
-- weekend posting odd; this watches the channels that never close, where a
-- weekend figure that size is worth a look on its own.
CREATE VIEW v_weekend_online_large AS
SELECT txn_id,
       account_id,
       txn_time,
       amount,
       channel
FROM transactions
WHERE channel IN ('ONLINE', 'POS')
  AND ABS(amount) >= 5000
  AND CAST(strftime('%w', txn_time) AS INTEGER) IN (0, 6)
ORDER BY account_id, txn_time;

-- 28. One reference used more than once on the same account. The duplicate
-- view needs the amount, the channel and five minutes to agree; a document
-- posted twice a day apart keeps its reference and nothing else, and the
-- reference is the one thing that says it is the same piece of paper.
CREATE VIEW v_reference_reused_same_account AS
SELECT account_id,
       reference,
       COUNT(*)             AS postings,
       GROUP_CONCAT(txn_id) AS txn_ids,
       MIN(txn_time)        AS first_time,
       MAX(txn_time)        AS last_time,
       SUM(amount)          AS net
FROM transactions
WHERE reference IS NOT NULL
GROUP BY account_id, reference
HAVING COUNT(*) > 1
ORDER BY account_id, reference;

-- 29. One account moving money through two or more channels inside the same
-- minute: a card, an ATM and the online bank at once is a person, not a
-- customer, and it is the shape a cloned card takes.
CREATE VIEW v_multiple_channels_same_minute AS
SELECT account_id,
       substr(txn_time, 1, 16)   AS txn_minute,
       COUNT(DISTINCT channel)   AS channels,
       COUNT(*)                  AS postings,
       GROUP_CONCAT(channel)     AS channel_list,
       GROUP_CONCAT(txn_id)      AS txn_ids
FROM transactions
GROUP BY account_id, substr(txn_time, 1, 16)
HAVING COUNT(DISTINCT channel) >= 2
ORDER BY account_id, txn_minute;

-- 30. Cash taken out in small pieces on one day, three or more times: a
-- withdrawal kept under the reporting line is how cash is moved without the
-- paper that a single large one would raise.
CREATE VIEW v_small_cash_same_day AS
SELECT account_id,
       substr(txn_time, 1, 10) AS txn_day,
       COUNT(*)                AS postings,
       ROUND(SUM(amount), 2)   AS total,
       GROUP_CONCAT(txn_id)    AS txn_ids
FROM transactions
WHERE channel = 'ATM'
  AND amount < 1000
GROUP BY account_id, substr(txn_time, 1, 10)
HAVING COUNT(*) >= 3
ORDER BY account_id, txn_day;

-- 31. A large round amount: a posting of 5,000 or more that is an exact
-- multiple of 1,000. Real trade is rarely that tidy, and a tidy figure moving
-- is the first thing a reviewer looks at.
CREATE VIEW v_large_round_amount AS
SELECT txn_id, account_id, txn_time, amount, channel, reference
FROM transactions
WHERE amount >= 5000
  AND amount = CAST(amount / 1000 AS INTEGER) * 1000
ORDER BY amount DESC, txn_id;

-- 32. The same amount through two different channels on one day for one
-- account: a card and a transfer of the same figure is either a coincidence
-- or one payment made twice, and it is worth a look either way.
CREATE VIEW v_two_channels_same_amount_same_day AS
SELECT a.account_id,
       substr(a.txn_time, 1, 10) AS txn_day,
       a.amount,
       a.channel                  AS first_channel,
       b.channel                  AS second_channel,
       a.txn_id                   AS first_txn,
       b.txn_id                   AS second_txn
FROM transactions a
JOIN transactions b
  ON a.account_id = b.account_id
 AND substr(a.txn_time, 1, 10) = substr(b.txn_time, 1, 10)
 AND a.amount = b.amount
 AND a.channel < b.channel
ORDER BY a.account_id, txn_day, a.amount;

-- 33. One reference used on two different accounts: a reference belongs to the
-- account it was raised for, so the same one elsewhere is a misposting or a
-- reference copied on purpose.
CREATE VIEW v_reference_across_accounts AS
SELECT reference,
       COUNT(DISTINCT account_id) AS accounts,
       GROUP_CONCAT(DISTINCT account_id) AS account_list,
       COUNT(*)                   AS postings
FROM transactions
WHERE reference IS NOT NULL AND reference <> ''
GROUP BY reference
HAVING COUNT(DISTINCT account_id) >= 2
ORDER BY reference;

-- 34. A branch posting outside the hours a branch is open: either a back office
-- entry made late, or a posting that did not happen at the counter it claims.
CREATE VIEW v_after_hours_branch AS
SELECT txn_id, account_id, txn_time, amount, channel, reference
FROM transactions
WHERE channel = 'BRANCH'
  AND (
    CAST(substr(txn_time, 12, 2) AS INTEGER) >= 17
    OR CAST(substr(txn_time, 12, 2) AS INTEGER) < 9
  )
ORDER BY txn_time, txn_id;

-- 35. The same amount twice on one account within five minutes: a double post
-- from a retried request, or a payment made twice at the counter.
CREATE VIEW v_duplicate_within_minutes AS
SELECT a.account_id,
       a.amount,
       a.txn_time                 AS first_time,
       b.txn_time                 AS second_time,
       a.txn_id                   AS first_txn,
       b.txn_id                   AS second_txn
FROM transactions a
JOIN transactions b
  ON a.account_id = b.account_id
 AND a.amount = b.amount
 AND a.txn_id < b.txn_id
 AND (julianday(b.txn_time) - julianday(a.txn_time)) * 24 * 60 <= 5
ORDER BY a.account_id, a.txn_time;

-- 36. An account quiet for a month and then moving again: a dormant account
-- coming back to life is either the customer returning or someone who found it.
CREATE VIEW v_dormant_then_back AS
SELECT t.account_id,
       MAX(prev.last_seen)            AS last_seen_before,
       MIN(t.txn_time)                AS first_posting_after,
       CAST(julianday(MIN(t.txn_time)) - julianday(MAX(prev.last_seen)) AS INTEGER)
                                      AS days_quiet,
       COUNT(*)                       AS postings_after
FROM transactions t
JOIN (
  SELECT a.account_id, a.txn_time AS last_seen
  FROM transactions a
) prev
  ON prev.account_id = t.account_id
 AND prev.last_seen < t.txn_time
WHERE julianday(t.txn_time) - julianday(prev.last_seen) > 30
GROUP BY t.account_id
ORDER BY days_quiet DESC;
