WITH stats AS (
    SELECT r.reader_id, r.full_name, COUNT(l.loan_id) AS cnt
    FROM readers r LEFT JOIN loans l ON l.reader_id = r.reader_id
    GROUP BY r.reader_id, r.full_name
)
SELECT *, DENSE_RANK() OVER (ORDER BY cnt DESC) AS rnk FROM stats LIMIT 15;

SELECT l.reader_id, f.amount, SUM(f.amount) OVER (PARTITION BY l.reader_id ORDER BY f.fine_id) AS running_sum
FROM fines f JOIN loans l ON l.loan_id = f.loan_id LIMIT 20;

EXPLAIN ANALYZE SELECT loan_id FROM loans WHERE reader_id = 42 AND status = 'active';
CREATE INDEX IF NOT EXISTS idx_loans_reader_status ON loans (reader_id, status);
EXPLAIN ANALYZE SELECT loan_id FROM loans WHERE reader_id = 42 AND status = 'active';
