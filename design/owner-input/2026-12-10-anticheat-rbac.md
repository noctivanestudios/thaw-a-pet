# Owner input 2026-12-10: anti-cheat system and in-game RBAC

Verbatim (Ukrainian), as sent by the owner. Image: `img/2026-12-10-admin-architecture.png`.

## Message

> Треба буде ще закласти систему античіту. Це дуже важливо.
> Якщо ти пишеш важливі системи, обов'язково закладай для них автоматичні тести. Це робиш ти.
> Сам своїм тестам ти не маєш права довіряти
> Наскільки вони правильні - вже оцінить кодекс.
>
> У нас багато систем вже є, то це просто щоб формалізувати, що у нас буде цей функціонал.
>
> Крім цього, треба реалізувати RBAC систему адміниських прав вже у самій грі. Вона має конектитись до того сервіса що в адмін панелі, але мати обмежений функціонал

## Pasted block 1

> Превентивний захист — Серверна авторитетність, валідація, захист транзакцій.
> Виявлення — Моніторинг аномалій економіки та поведінки гравців.
> Локалізація загрози — Можливість миттєво вимкнути трейдинг, окремі механіки або джерела доходу.
> Розслідування — Історія походження кожного пета та економічних транзакцій.
> Відновлення — Вибіркове відкочування незаконних операцій без глобального вайпу.
> Безперервний аудит — Автоматичні security-тести після кожного оновлення гри.

## Pasted block 2 ("What I would implement in Thaw a Pet!")

> Prevention — Серверна валідація та блокування незаконних операцій.
> Detection — Накопичення підозрілих подій, як у Bee Swarm.
> Forensics — Історія походження кожного пета та руху валюти.
> Containment — Заморожування підозрілих активів та аварійне вимкнення механік.
> Recovery — Вибіркове відкочування незаконних транзакцій.
> Enforcement — Автоматичні та ручні санкції, хвилі банів.

## Image: "3. Як це архітектурно реалізувати"

Admin Place (Control Center) -> Admin Command Service (Permissions · Validation · Audit) -> Messaging (commands),
MemoryStore (live state), DataStore (persistent state) -> Game Server 1..3 (Admin Agent).

## Notes (coordinator)

- Owner: many of these systems already exist; this formalises that the game has this functionality.
- In-game RBAC: admin rights inside the game itself, connected to the same service as the admin place, with a
  limited function set.
- Standing rule from this message: every important system gets automated tests written by Claude; Codex
  judges whether the tests are correct (Claude must not trust its own tests).
- "Like Bee Swarm" refers to the public pattern of accumulating suspicious events before acting; no code,
  names or assets of that game are used.
