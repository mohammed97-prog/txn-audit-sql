-- 910 ends the day in credit: 1,000 in, 500 out.
INSERT INTO transactions VALUES
 (11, 910, '2026-11-20 09:00:00',  1000.0, 'BRANCH', NULL),
 (12, 910, '2026-11-20 12:00:00',  -500.0, 'ATM',    NULL);
-- 911 ends the day overdrawn: 100 in, 900 out.
INSERT INTO transactions VALUES
 (13, 911, '2026-11-20 09:30:00',   100.0, 'BRANCH', NULL),
 (14, 911, '2026-11-20 13:00:00',  -900.0, 'ATM',    NULL);
-- 912 dips below zero and is covered again the same day: not listed.
INSERT INTO transactions VALUES
 (15, 912, '2026-11-20 10:00:00',   500.0, 'BRANCH', NULL),
 (16, 912, '2026-11-20 11:00:00', -2000.0, 'ATM',    NULL),
 (17, 912, '2026-11-20 16:00:00',  3000.0, 'BRANCH', NULL);
