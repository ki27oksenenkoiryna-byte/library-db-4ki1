-- 1. SCHEMA
DROP TABLE IF EXISTS fines, loans, copies, book_authors, books, publishers, authors, readers, faculties_groups CASCADE;

CREATE TABLE faculties_groups (
    group_id SERIAL PRIMARY KEY,
    group_name VARCHAR(50) NOT NULL UNIQUE,
    faculty_name VARCHAR(120) NOT NULL
);

CREATE TABLE readers (
    reader_id SERIAL PRIMARY KEY,
    full_name VARCHAR(150) NOT NULL,
    reader_type VARCHAR(20) NOT NULL CHECK (reader_type IN ('student', 'teacher')),
    group_id INT REFERENCES faculties_groups(group_id) ON DELETE SET NULL,
    email VARCHAR(120) NOT NULL UNIQUE,
    registered_at DATE NOT NULL DEFAULT CURRENT_DATE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE authors (
    author_id SERIAL PRIMARY KEY,
    full_name VARCHAR(150) NOT NULL,
    birth_year INT CHECK (birth_year IS NULL OR birth_year BETWEEN 1000 AND 2026),
    country VARCHAR(80)
);

CREATE TABLE publishers (
    publisher_id SERIAL PRIMARY KEY,
    name VARCHAR(120) NOT NULL UNIQUE,
    city VARCHAR(80) NOT NULL
);

CREATE TABLE books (
    book_id SERIAL PRIMARY KEY,
    title VARCHAR(220) NOT NULL,
    isbn VARCHAR(24) NOT NULL UNIQUE,
    publisher_id INT NOT NULL REFERENCES publishers(publisher_id) ON DELETE RESTRICT,
    publish_year INT NOT NULL CHECK (publish_year BETWEEN 1800 AND 2026),
    category VARCHAR(80) NOT NULL,
    pages INT NOT NULL CHECK (pages > 0)
);

CREATE TABLE book_authors (
    book_id INT NOT NULL REFERENCES books(book_id) ON DELETE CASCADE,
    author_id INT NOT NULL REFERENCES authors(author_id) ON DELETE CASCADE,
    PRIMARY KEY (book_id, author_id)
);

CREATE TABLE copies (
    copy_id SERIAL PRIMARY KEY,
    book_id INT NOT NULL REFERENCES books(book_id) ON DELETE CASCADE,
    inventory_number VARCHAR(40) NOT NULL UNIQUE,
    condition VARCHAR(20) NOT NULL DEFAULT 'good' CHECK (condition IN ('new', 'good', 'worn', 'damaged')),
    status VARCHAR(20) NOT NULL DEFAULT 'available' CHECK (status IN ('available', 'borrowed', 'lost', 'repair')),
    shelf_location VARCHAR(50) NOT NULL
);

CREATE TABLE loans (
    loan_id SERIAL PRIMARY KEY,
    copy_id INT NOT NULL REFERENCES copies(copy_id) ON DELETE RESTRICT,
    reader_id INT NOT NULL REFERENCES readers(reader_id) ON DELETE RESTRICT,
    loan_date DATE NOT NULL DEFAULT CURRENT_DATE,
    due_date DATE NOT NULL,
    return_date DATE,
    status VARCHAR(20) NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'returned', 'overdue')),
    CONSTRAINT chk_due_after_loan CHECK (due_date >= loan_date),
    CONSTRAINT chk_return_after_loan CHECK (return_date IS NULL OR return_date >= loan_date)
);

CREATE TABLE fines (
    fine_id SERIAL PRIMARY KEY,
    loan_id INT NOT NULL UNIQUE REFERENCES loans(loan_id) ON DELETE CASCADE,
    amount NUMERIC(10, 2) NOT NULL CHECK (amount > 0),
    reason VARCHAR(200) NOT NULL,
    is_paid BOOLEAN NOT NULL DEFAULT FALSE,
    created_at DATE NOT NULL DEFAULT CURRENT_DATE
);

-- 2. LOGIC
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

-- 3. SEED
INSERT INTO faculties_groups (group_name, faculty_name) VALUES
('4КІ1','КІ'),('3КІ1','КІ'),('4КН1','КН'),('3ЕП1','ЕП'),('2ПІ1','ПІ'),('1АТ1','АТ'),('Каф-ІТ','ІТ'),('Каф-МТ','МТ');

INSERT INTO publishers (name, city) VALUES
('А-БА-БА-ГА-ЛА-МА-ГА','Київ'),('ВСЛ','Львів'),('Фоліо','Харків'),('Новий Світ','Львів'),
('Каравела','Київ'),('Ранок','Харків'),('Основи','Київ'),('Магнолія','Львів');

INSERT INTO authors (full_name, birth_year, country)
SELECT 'Автор ' || g, 1950 + (g % 45), 'Україна' FROM generate_series(1, 30) g;

INSERT INTO readers (full_name, reader_type, group_id, email)
SELECT 'Читач ' || g, CASE WHEN g % 12 = 0 THEN 'teacher' ELSE 'student' END, ((g - 1) % 8) + 1, 'r' || g || '@vtfk.edu.ua'
FROM generate_series(1, 120) g;

INSERT INTO books (title, isbn, publisher_id, publish_year, category, pages)
SELECT 'Книга ' || g, '978-966-' || LPAD(g::TEXT, 5, '0'), ((g - 1) % 8) + 1, 2000 + (g % 26), 'ІТ', 200 + (g % 250)
FROM generate_series(1, 80) g;

INSERT INTO book_authors (book_id, author_id)
SELECT DISTINCT ((g - 1) % 80) + 1, ((g * 3 - 1) % 30) + 1 FROM generate_series(1, 160) g LIMIT 120;

INSERT INTO copies (book_id, inventory_number, shelf_location)
SELECT ((g - 1) % 80) + 1, 'INV-' || LPAD(g::TEXT, 5, '0'), 'Стел-' || ((g % 10) + 1) FROM generate_series(1, 240) g;

ALTER TABLE loans DISABLE TRIGGER trg_loans_after_insert;
INSERT INTO loans (copy_id, reader_id, loan_date, due_date, return_date, status)
SELECT ((g - 1) % 240) + 1, ((g * 7 - 1) % 120) + 1, DATE '2025-09-01' + (g % 300),
       DATE '2025-09-15' + (g % 300), CASE WHEN g <= 360 THEN DATE '2025-09-20' + (g % 300) END,
       CASE WHEN g <= 360 THEN 'returned' ELSE 'active' END
FROM generate_series(1, 450) g;
ALTER TABLE loans ENABLE TRIGGER trg_loans_after_insert;

INSERT INTO fines (loan_id, amount, reason, is_paid)
SELECT g, 50 + (g % 10) * 10, 'Прострочення', (g % 2 = 0) FROM generate_series(1, 90) g;

SELECT (SELECT COUNT(*) FROM readers) + (SELECT COUNT(*) FROM books) + (SELECT COUNT(*) FROM copies)
     + (SELECT COUNT(*) FROM loans) + (SELECT COUNT(*) FROM fines) + (SELECT COUNT(*) FROM book_authors) AS total_rows;

-- 4. ANALYTICS & EXPLAIN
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
