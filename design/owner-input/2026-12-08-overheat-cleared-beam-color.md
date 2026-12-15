# Owner input 2026-12-08: overheat on cleared sections, beam colour

> [img/2026-12-08-overheat-cleared-beam-color.png] якщо я продовжую тиснути на секцію яку я вже зачистив -
> overheat чомусь не зараховується. І не одразу застосовується колір мого лазеру який я вибрав. Лише через
> деякий час. І то не завжди. При overheat він всерінво чомусь стає дефолтний

1. Holding the beam on a section (line segment) already melted does not count as overheat. Expected: a
   beam on ice that gives no progress (a cleared segment) counts like a miss (R42 excursion), with the
   same slip grace.
2. The chosen beam look (Style) applies late, not always; on overheat the beam turns default anyway.
