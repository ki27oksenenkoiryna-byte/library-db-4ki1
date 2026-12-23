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
