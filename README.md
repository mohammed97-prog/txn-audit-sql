# txn-audit-sql

SQL views that flag unusual bank transactions for manual review.

| View | What it flags |
| --- | --- |
| `v_possible_duplicates` | same account, amount and channel within 5 minutes, with the same reference or with no reference on either row |
| `v_large_amounts` | amounts over 3x the account average, or 10,000 and above |
| `v_night_activity` | online or ATM transactions between 00:00 and 05:00 |
| `v_bursts` | 5 or more transactions by one account in one hour |
| `v_round_amounts` | exact multiples of 1,000 at 10,000 or above |
| `v_quick_reversals` | same amount with the opposite sign on one account within 60 minutes |
| `v_daily_totals` | not a flag: money in, money out and count per account per day, for reviewing a flagged account |
| `v_structuring` | 3 or more cash or branch deposits under 10,000 by one account in a day, totalling 10,000 or more |
| `v_dormant_accounts` | no transaction in the last 90 days, counted from the latest transaction in the table |
| `v_pass_through` | 5,000 or more in and out of one account on the same day, with at least 90% of it leaving again |
| `v_velocity_spike` | 4 or more transactions on a day at 3x the account's own average daily count |
| `v_dormant_reactivated` | 5,000 or more moving on an account that had no transaction for 90 days before it |
| `v_reference_reuse` | the same reference on transactions in more than one account |
| `v_new_account_large_first` | an account whose first transaction is 5,000 or more |
| `v_weekend_large_cash` | 5,000 or more through a branch or an ATM on a Saturday or Sunday |
| `v_account_summary` | not a flag: per account, the count, first and last date, money in, money out and the net movement, for reviewing an account another view flagged |
| `v_channel_mix` | not a flag: per account and channel, the count, money in, money out and the net, so an account's behaviour by channel can be read before trusting a single flag |
| `v_missing_reference` | a branch or ATM transaction with no reference on it, so it cannot be traced back to a receipt or a slip. Online and POS rows are left out, they carry the reference from the network |
| `v_cash_heavy_account` | not a flag: accounts with at least three transactions where four fifths or more are at an ATM or a branch, with the count, the percentage and the money out, for reading an account's behaviour rather than judging it |
| `v_branch_night_cash` | a branch transaction outside branch hours, between 22:00 and 05:59, which is either the wrong channel keyed on the row or something to explain. ATM and online rows are left out |
| `v_daily_net_swing` | an account-day that moved 5,000 or more and at least three times the account's average daily movement, counted over the days the account was used, with the day's net and that average |
| `v_cash_split_channels` | the same amount through an ATM and over the counter on the same day for one account, which is either a customer working around a limit or a posting keyed twice |
| `v_dormant_then_back` | an account quiet for a month and then moving again: a dormant account coming back is either the customer returning or someone who found it |
| `v_duplicate_within_minutes` | the same amount twice on one account within five minutes, a double post from a retried request or a payment made twice |
| `v_after_hours_branch` | a branch posting outside the hours a branch is open, either a late back office entry or a posting that did not happen at the counter it claims |
| `v_reference_across_accounts` | one reference used on two different accounts. A reference belongs to the account it was raised for, so the same one elsewhere is a misposting or a copy |
| `v_two_channels_same_amount_same_day` | the same amount through two different channels on one day for one account, either a coincidence or one payment made twice |
| `v_large_round_amount` | a posting of 5,000 or more that is an exact multiple of 1,000. Real trade is rarely that tidy, and a tidy figure moving is where a reviewer looks first |
| `v_small_cash_same_day` | three or more ATM withdrawals under 1000 on one day for one account, with the count and the total. Cash kept under the reporting line is how money moves without the paper a single large withdrawal would raise |
| `v_multiple_channels_same_minute` | one account through two or more channels inside the same minute, with the channels and the ids. A card, an ATM and the online bank at once is a person rather than a customer, and it is the shape a cloned card takes |
| `v_reference_reused_same_account` | one reference used more than once on the same account, with the count, the transaction ids and the net. The duplicate view needs the amount, the channel and five minutes to agree; a document posted twice a day apart keeps only its reference |
| `v_weekend_online_large` | 5,000 or more moving online or by card at the weekend. The weekend cash view watches the counter and the ATM, where a shut branch makes a weekend posting odd; this watches the channels that never close |
| `v_large_reversal` | 5,000 or more that came back out with the opposite sign within a day, with the hours between. The quick reversal view looks at an hour, where a mistyped posting is corrected; this looks at a day, where a payment is recalled or a salary pulled back |
| `v_dormant_then_split` | an account quiet for 90 days or more that then moved three or more times in one day, with the quiet days, the count and the day's net. The dormant and reactivated view catches one large posting waking an account; this catches a burst, which is how a bought or borrowed account is usually used |
| `v_same_day_same_amount` | the same amount on one account more than once in a day under different references: the duplicate check catches a posting that repeated its reference, this one catches the same figure posted twice as two separate payments, which the customer then disputes |
| `v_same_amount_across_accounts` | the same amount of 1,000 or more at two or more accounts on one day, with how many accounts and which, which can be one payment split across accounts or money moving through several hands at once |

## Try it

Needs the `sqlite3` command line tool.

```
./run_demo.sh
./run_tests.sh
```

`run_demo.sh` loads the small dataset in `sample_data.sql` and prints each
view. `run_tests.sh` builds a throwaway database from `tests/duplicate_cases.sql`
and checks that `v_possible_duplicates` flags exactly the pairs it should, and
that `v_account_summary` totals an account the way the rows say it should.

## How duplicates are matched

An empty reference cannot identify a transaction, so it is never compared as
if it could: two rows with no reference are not the same document just because
both are blank. Instead, rows with no reference are matched on the account, the
amount, the channel and the five minute window, and are flagged only when all
of those agree. A pair where one row has a reference and the other does not is
not flagged, because the references disagree.
The thresholds are examples. Real limits depend on the product and customer
segment.

The date functions are SQLite specific. For Oracle, replace `julianday`
differences with date subtraction and `strftime` with `TO_CHAR`.
