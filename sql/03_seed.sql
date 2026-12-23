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
