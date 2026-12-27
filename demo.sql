-- ==========================================
-- 1. SCHEMA
-- ==========================================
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

-- ==========================================
-- 2. LOGIC (FUNCTIONS, TRIGGERS, VIEWS)
-- ==========================================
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

DROP TRIGGER IF EXISTS trg_loans_after_insert ON loans;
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

DROP TRIGGER IF EXISTS trg_loans_after_return ON loans;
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
SELECT b.book_id,
       b.title,
       COALESCE(STRING_AGG(DISTINCT a.full_name, ', '), 'Не вказано') AS authors,
       b.category,
       COUNT(DISTINCT c.copy_id) AS total_copies,
       COUNT(DISTINCT c.copy_id) FILTER (WHERE c.status = 'available') AS available_copies
FROM books b
LEFT JOIN book_authors ba ON ba.book_id = b.book_id
LEFT JOIN authors a ON a.author_id = ba.author_id
LEFT JOIN copies c ON c.book_id = b.book_id
GROUP BY b.book_id, b.title, b.category;

CREATE OR REPLACE VIEW v_active_loans_overview AS
SELECT l.loan_id, r.full_name, b.title, l.due_date, l.status
FROM loans l
JOIN readers r ON r.reader_id = l.reader_id
JOIN copies c ON c.copy_id = l.copy_id
JOIN books b ON b.book_id = c.book_id
WHERE l.return_date IS NULL;

-- ==========================================
-- 3. SEED DATA
-- ==========================================
INSERT INTO faculties_groups (group_name, faculty_name) VALUES
('4КІ1', 'Комп''ютерна інженерія'),
('3КІ1', 'Комп''ютерна інженерія'),
('4КН1', 'Комп''ютерні науки'),
('3ЕП1', 'Економіка та підприємництво'),
('2ПІ1', 'Програмна інженерія'),
('1АТ1', 'Автомобільний транспорт'),
('Каф-ІТ', 'Кафедра інформаційних технологій'),
('Каф-МТ', 'Кафедра математичних технологій');

INSERT INTO publishers (name, city) VALUES
('А-БА-БА-ГА-ЛА-МА-ГА', 'Київ'),
('Видавництво Старого Лева', 'Львів'),
('Фоліо', 'Харків'),
('Новий Світ', 'Львів'),
('Каравела', 'Київ'),
('Ранок', 'Харків'),
('Основи', 'Київ'),
('Магнолія', 'Львів');

INSERT INTO authors (full_name, birth_year, country) VALUES
('Тарас Шевченко', 1814, 'Україна'),
('Леся Українка', 1871, 'Україна'),
('Іван Франко', 1856, 'Україна'),
('Ліна Костенко', 1930, 'Україна'),
('Михайло Коцюбинський', 1864, 'Україна'),
('Василь Стус', 1938, 'Україна'),
('Григорій Сковорода', 1722, 'Україна'),
('Ольга Кобилянська', 1863, 'Україна'),
('Марко Вовчок', 1833, 'Україна'),
('Панас Мирний', 1849, 'Україна'),
('Володимир Винниченко', 1880, 'Україна'),
('Микола Хвильовий', 1893, 'Україна'),
('Валер''ян Підмогильний', 1901, 'Україна'),
('Олександр Довженко', 1894, 'Україна'),
('Остап Вишня', 1889, 'Україна'),
('Євген Плужник', 1898, 'Україна'),
('Богдан-Ігор Антонич', 1909, 'Україна'),
('Василь Симоненко', 1935, 'Україна'),
('Іван Багряний', 1906, 'Україна'),
('Улас Самчук', 1905, 'Україна'),
('Олесь Гончар', 1918, 'Україна'),
('Павло Загребельний', 1924, 'Україна'),
('Юрій Андрухович', 1960, 'Україна'),
('Сергій Жадан', 1974, 'Україна'),
('Оксана Забужко', 1960, 'Україна'),
('Марія Матіос', 1959, 'Україна'),
('Юрій Винничук', 1952, 'Україна'),
('Володимир Рутківський', 1937, 'Україна'),
('Наталка Білоцерківець', 1954, 'Україна'),
('Ірина Вільде', 1907, 'Україна');

INSERT INTO readers (full_name, reader_type, group_id, email)
SELECT
    (ARRAY[
        'Олена Коваленко','Олександр Бондаренко','Ірина Ткаченко','Андрій Кравченко',
        'Марія Олійник','Максим Шевчук','Софія Поліщук','Богдан Савченко',
        'Анна Мельник','Дмитро Лисенко','Дарина Марченко','Артем Романенко',
        'Катерина Гончарук','Назар Клименко','Вікторія Павленко','Тарас Кравчук',
        'Юлія Сидоренко','Владислав Мороз','Анастасія Руденко','Роман Козак'
    ])[((g - 1) % 20) + 1] || ' #' || g,
    CASE WHEN g % 12 = 0 THEN 'teacher' ELSE 'student' END,
    ((g - 1) % 8) + 1,
    'reader' || g || '@vtfk.edu.ua'
FROM generate_series(1, 120) g;

INSERT INTO books (title, isbn, publisher_id, publish_year, category, pages)
SELECT
    (ARRAY[
        'Кобзар','Лісова пісня','Захар Беркут','Маруся Чурай','Intermezzo',
        'Тіні забутих предків','Місто','Тигролови','Сад Гетсиманський','Собор',
        'Чорна рада','Камінний хрест','Хіба ревуть воли, як ясла повні?','Земля','Вальдшнепи',
        'Повість полум''яних літ','Зачарована Десна','Вишневі усмішки','Москов''яда','Ворошиловград'
    ])[((g - 1) % 20) + 1] || CASE WHEN g > 20 THEN ' (вид. ' || ((g - 1) / 20 + 1) || ')' ELSE '' END,
    '978-966-' || LPAD(g::TEXT, 5, '0'),
    ((g - 1) % 8) + 1,
    2000 + (g % 26),
    (ARRAY[
        'Класика','Драма','Історія','Поезія','Проза',
        'Класика','Проза','Пригоди','Роман','Роман',
        'Історія','Новели','Класика','Роман','Проза',
        'Історія','Автобіографія','Гумор','Сатира','Сучасна проза'
    ])[((g - 1) % 20) + 1],
    200 + (g % 250)
FROM generate_series(1, 80) g;

INSERT INTO book_authors (book_id, author_id)
SELECT DISTINCT ((g - 1) % 80) + 1, ((g * 3 - 1) % 30) + 1
FROM generate_series(1, 180) g
LIMIT 120;

INSERT INTO copies (book_id, inventory_number, shelf_location)
SELECT ((g - 1) % 80) + 1, 'INV-' || LPAD(g::TEXT, 5, '0'), 'Стел-' || ((g % 10) + 1)
FROM generate_series(1, 240) g;

ALTER TABLE loans DISABLE TRIGGER trg_loans_after_insert;
INSERT INTO loans (copy_id, reader_id, loan_date, due_date, return_date, status)
SELECT ((g - 1) % 240) + 1,
       ((g * 7 - 1) % 120) + 1,
       DATE '2025-09-01' + (g % 300),
       DATE '2025-09-15' + (g % 300),
       CASE WHEN g <= 360 THEN DATE '2025-09-20' + (g % 300) END,
       CASE WHEN g <= 360 THEN 'returned' ELSE 'active' END
FROM generate_series(1, 450) g;
ALTER TABLE loans ENABLE TRIGGER trg_loans_after_insert;

INSERT INTO fines (loan_id, amount, reason, is_paid)
SELECT g, 50 + (g % 10) * 10, 'Прострочення повернення', (g % 2 = 0)
FROM generate_series(1, 90) g;

-- ==========================================
-- 4. VERIFICATION & ANALYTICS
-- ==========================================
SELECT 'faculties_groups' AS tbl, COUNT(*) FROM faculties_groups
UNION ALL SELECT 'publishers', COUNT(*) FROM publishers
UNION ALL SELECT 'authors', COUNT(*) FROM authors
UNION ALL SELECT 'readers', COUNT(*) FROM readers
UNION ALL SELECT 'books', COUNT(*) FROM books
UNION ALL SELECT 'book_authors', COUNT(*) FROM book_authors
UNION ALL SELECT 'copies', COUNT(*) FROM copies
UNION ALL SELECT 'loans', COUNT(*) FROM loans
UNION ALL SELECT 'fines', COUNT(*) FROM fines;

SELECT * FROM v_book_catalog ORDER BY book_id LIMIT 20;

WITH stats AS (
    SELECT r.reader_id, r.full_name, COUNT(l.loan_id) AS cnt
    FROM readers r LEFT JOIN loans l ON l.reader_id = r.reader_id
    GROUP BY r.reader_id, r.full_name
)
SELECT *, DENSE_RANK() OVER (ORDER BY cnt DESC) AS rnk FROM stats LIMIT 15;

SELECT l.reader_id, f.amount, SUM(f.amount) OVER (PARTITION BY l.reader_id ORDER BY f.fine_id) AS running_sum
FROM fines f JOIN loans l ON l.loan_id = f.loan_id LIMIT 20;

CREATE INDEX IF NOT EXISTS idx_loans_reader_status ON loans (reader_id, status);
EXPLAIN ANALYZE SELECT loan_id FROM loans WHERE reader_id = 42 AND status = 'active';
=
