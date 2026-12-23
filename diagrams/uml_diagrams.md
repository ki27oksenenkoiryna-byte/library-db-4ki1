flowchart LR
    Reader((Читач)) --> UC1(Каталог)
    Librarian((Бібліотекар)) --> UC2(Видача книги)
    Librarian --> UC3(Повернення книги)
    Admin((Адмін БД)) --> UC4(Ролі доступу)
