-- Four identical transactions: two carry no reference, two share one.
INSERT INTO transactions VALUES
 (1, 900, '2026-11-20 10:00:00', 5000.0, 'BRANCH', NULL),
 (2, 900, '2026-11-20 10:01:00', 5000.0, 'BRANCH', NULL),
 (3, 900, '2026-11-20 10:02:00', 5000.0, 'BRANCH', 'R9001'),
 (4, 900, '2026-11-20 10:03:00', 5000.0, 'BRANCH', 'R9001');
-- Same money and time on two channels: different transactions.
INSERT INTO transactions VALUES
 (5, 901, '2026-11-20 11:00:00', 7000.0, 'ONLINE', NULL),
 (6, 901, '2026-11-20 11:01:00', 7000.0, 'BRANCH', NULL);
-- Same everything ten minutes apart: different transactions.
INSERT INTO transactions VALUES
 (7, 902, '2026-11-20 12:00:00', 9000.0, 'BRANCH', NULL),
 (8, 902, '2026-11-20 12:10:00', 9000.0, 'BRANCH', NULL);
-- One reference present, one absent: the reference disagrees, so not a pair.
INSERT INTO transactions VALUES
 (9, 903, '2026-11-20 13:00:00', 1000.0, 'BRANCH', NULL),
 (10, 903, '2026-11-20 13:01:00', 1000.0, 'BRANCH', 'R9002');
-- A branch posting keyed at night: a branch is closed then, so the row is
-- either the wrong channel or something to explain.
INSERT INTO transactions VALUES
 (11, 904, '2026-11-21 23:40:00', 2500.0, 'BRANCH', 'R9100');
-- A quiet account with one very busy day: five days of 100 and one of 20,000.
INSERT INTO transactions VALUES
 (12, 905, '2026-11-01 10:00:00',    100.0, 'POS',    'R9201'),
 (13, 905, '2026-11-02 10:00:00',    100.0, 'POS',    'R9202'),
 (14, 905, '2026-11-03 10:00:00',    100.0, 'POS',    'R9203'),
 (15, 905, '2026-11-04 10:00:00',    100.0, 'POS',    'R9204'),
 (16, 905, '2026-11-05 10:00:00',    100.0, 'POS',    'R9205'),
 (17, 905, '2026-11-06 10:00:00',  20000.0, 'ONLINE', 'R9206');
-- The same amount through an ATM and over the counter on one day.
INSERT INTO transactions VALUES
 (18, 906, '2026-11-22 09:30:00', 3000.0, 'ATM',    'R9301'),
 (19, 906, '2026-11-22 15:10:00', 3000.0, 'BRANCH', 'R9302');
-- The same amount at two different accounts on one day.
INSERT INTO transactions VALUES
 (20, 907, '2026-11-23 10:00:00', 1500.0, 'ONLINE', 'R9401'),
 (21, 908, '2026-11-23 10:05:00', 1500.0, 'ONLINE', 'R9402');
-- An account that sat still for months and then moved three times in one day.
INSERT INTO transactions VALUES
 (22, 909, '2026-06-01 10:00:00',  400.0, 'ATM',    'R9501'),
 (23, 909, '2026-11-25 10:00:00',  100.0, 'POS',    'R9502'),
 (24, 909, '2026-11-25 11:00:00',  200.0, 'POS',    'R9503'),
 (25, 909, '2026-11-25 15:00:00',  300.0, 'ONLINE', 'R9504');
-- A large credit pulled back the same day, and a small one that is not large
-- enough to be this check's business.
INSERT INTO transactions VALUES
 (26, 910, '2026-11-26 09:00:00',  8000.0, 'ONLINE', 'R9601'),
 (27, 910, '2026-11-26 15:00:00', -8000.0, 'ONLINE', 'R9602'),
 (28, 911, '2026-11-26 09:00:00',   900.0, 'POS',    'R9603'),
 (29, 911, '2026-11-26 15:00:00',  -900.0, 'POS',    'R9604');
-- A large online posting on a Saturday, and the same size on a weekday.
INSERT INTO transactions VALUES
 (30, 912, '2026-11-28 10:00:00', 6000.0, 'ONLINE', 'R9701'),
 (31, 912, '2026-11-26 10:00:00', 6000.0, 'ONLINE', 'R9702');

-- One reference used twice on one account, days apart and for different
-- amounts, which is the same slip posted twice rather than a pair of payments.
INSERT INTO transactions VALUES
 (32, 913, '2026-11-27 09:00:00', 700.0, 'BRANCH', 'R9801'),
 (33, 913, '2026-11-29 09:00:00', 250.0, 'BRANCH', 'R9801');

-- One account through the ATM and the online bank inside the same minute.
INSERT INTO transactions VALUES
 (34, 914, '2026-11-30 12:00:10', 500.0, 'ATM',    'R9901'),
 (35, 914, '2026-11-30 12:00:40', 750.0, 'ONLINE', 'R9902');

-- Three ATM withdrawals under 1000 on the same day for one account.
INSERT INTO transactions VALUES
 (36, 915, '2026-12-01 09:10:00', 900.0, 'ATM', 'R9911'),
 (37, 915, '2026-12-01 11:40:00', 910.0, 'ATM', 'R9912'),
 (38, 915, '2026-12-01 16:05:00', 920.0, 'ATM', 'R9913');

-- A tidy 7,000 in, and a 7,250 that is not round at all.
INSERT INTO transactions VALUES
 (39, 916, '2026-12-02 10:00:00', 7000.0, 'ONLINE', 'R9921'),
 (40, 916, '2026-12-02 15:00:00', 7250.0, 'ONLINE', 'R9922');

-- The same 1,250 through the card and the online bank on one day.
INSERT INTO transactions VALUES
 (41, 917, '2026-12-03 09:30:00', 1250.0, 'CARD',   'R9931'),
 (42, 917, '2026-12-03 14:20:00', 1250.0, 'ONLINE', 'R9932');

-- The same reference raised on two accounts.
INSERT INTO transactions VALUES
 (43, 918, '2026-12-04 10:00:00', 400.0, 'BRANCH', 'R9941'),
 (44, 919, '2026-12-04 11:00:00', 650.0, 'BRANCH', 'R9941');

-- A branch posting at 19:40, after the counter closes.
INSERT INTO transactions VALUES
 (45, 920, '2026-12-05 19:40:00', 800.0, 'BRANCH', 'R9951');

-- The same 300 twice on one account, two minutes apart.
INSERT INTO transactions VALUES
 (46, 921, '2026-12-06 10:00:00', 300.0, 'ONLINE', 'R9961'),
 (47, 921, '2026-12-06 10:02:00', 300.0, 'ONLINE', 'R9962');

-- An account quiet for two months, then three postings in one week.
INSERT INTO transactions VALUES
 (48, 922, '2026-09-10 10:00:00', 200.0, 'BRANCH', 'R9971'),
 (49, 922, '2026-11-15 10:00:00', 150.0, 'BRANCH', 'R9972'),
 (50, 922, '2026-11-16 10:00:00', 250.0, 'BRANCH', 'R9973');
