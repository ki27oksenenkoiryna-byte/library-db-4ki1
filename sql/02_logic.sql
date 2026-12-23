CREATE OR REPLACE FUNCTION fn_trg_loans_after_insert() RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE v_status VARCHAR(20);
BEGIN
    SELECT status INTO v_status FROM copies WHERE copy_id = NEW.copy_id FOR UPDATE;
    IF v_status IS NULL OR v_status <> 'available' THEN
        RAISE EXCEPTION 'Примірник % недоступний', NEW.copy_id;
    END IF;
    UPDATE copies SET status = 'borrowed' WHERE copy_id = NEW.copy_id;
    RETURN NEW;
END; $$;

CREATE TRIGGER trg_loans_after_insert AFTER INSERT ON loans
FOR EACH ROW EXECUTE FUNCTION fn_trg_loans_after_insert();

CREATE OR REPLACE FUNCTION fn_trg_loans_after_return() RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE v_days INT;
BEGIN
    IF NEW.return_date IS NOT NULL THEN
        UPDATE copies SET status = 'available' WHERE copy_id = NEW.copy_id;
        IF NEW.return_date > NEW.due_date THEN
            v_days := NEW.return_date - NEW.due_date;
            INSERT INTO fines(loan_id, amount, reason)
            VALUES (NEW.loan_id, ROUND((v_days * 5.00)::NUMERIC, 2), 'Прострочення ' || v_days || ' дн.')
            ON CONFLICT (loan_id) DO NOTHING;
        END IF;
    END IF;
    RETURN NEW;
END; $$;

CREATE TRIGGER trg_loans_after_return AFTER UPDATE OF return_date, status ON loans
FOR EACH ROW EXECUTE FUNCTION fn_trg_loans_after_return();

CREATE OR REPLACE FUNCTION fn_return_book(p_loan_id INT, p_date DATE DEFAULT CURRENT_DATE) RETURNS TEXT LANGUAGE plpgsql AS $$
BEGIN
    UPDATE loans SET return_date = p_date, status = 'returned' WHERE loan_id = p_loan_id;
    RETURN 'OK #' || p_loan_id;
END; $$;

CREATE OR REPLACE PROCEDURE sp_mark_overdue_loans(p_as_of DATE DEFAULT CURRENT_DATE) LANGUAGE plpgsql AS $$
BEGIN
    UPDATE loans SET status = 'overdue' WHERE return_date IS NULL AND status = 'active' AND due_date < p_as_of;
END; $$;

CREATE OR REPLACE VIEW v_book_catalog AS
SELECT b.book_id, b.title, b.category, COUNT(c.copy_id) AS total_copies,
       COUNT(c.copy_id) FILTER (WHERE c.status = 'available') AS available_copies
FROM books b LEFT JOIN copies c ON c.book_id = b.book_id
GROUP BY b.book_id, b.title, b.category;

CREATE OR REPLACE VIEW v_active_loans_overview AS
SELECT l.loan_id, r.full_name, b.title, l.due_date, l.status
FROM loans l JOIN readers r ON r.reader_id = l.reader_id
JOIN copies c ON c.copy_id = l.copy_id JOIN books b ON b.book_id = c.book_id
WHERE l.return_date IS NULL;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'teacher_ro') THEN CREATE ROLE teacher_ro LOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'librarian_rw') THEN CREATE ROLE librarian_rw LOGIN; END IF;
END $$;

REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO teacher_ro, librarian_rw;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO teacher_ro;
GRANT SELECT, INSERT, UPDATE ON readers, books, book_authors, copies, loans, fines TO librarian_rw;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO librarian_rw;
