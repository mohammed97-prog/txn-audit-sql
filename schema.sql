CREATE TABLE transactions (
  txn_id      INTEGER PRIMARY KEY,
  account_id  INTEGER NOT NULL,
  txn_time    TEXT NOT NULL,      -- ISO format, YYYY-MM-DD HH:MM:SS
  amount      REAL NOT NULL,
  channel     TEXT NOT NULL,
  reference   TEXT
);
