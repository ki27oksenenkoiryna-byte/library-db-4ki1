erDiagram
    faculties_groups ||--o{ readers : "має"
    publishers ||--o{ books : "видає"
    books ||--o{ book_authors : "має"
    authors ||--o{ book_authors : "написав"
    books ||--o{ copies : "має"
    readers ||--o{ loans : "бере"
    copies ||--o{ loans : "видається"
    loans ||--o| fines : "штраф"
