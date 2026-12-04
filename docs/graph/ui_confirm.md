---
aliases: ["Вопрос y/n"]
tags: [rw-shared]
тип: общий хелпер
строка: 69
файл: lib/common.sh
---
# Вопрос y/n

`ui_confirm` · `lib/common.sh` L69

`ui_confirm ВОПРОС`: дописывает `(y/n)` (`ui_yn`: y зелёная, n красная), пишет в stderr. Код 0 только по `y`/`Y`/`д`/`Д`; Enter и EOF означают «нет». В словарях `(y/n)` не пишем: это проверяет `tests/behaviour.sh`.

## Откуда вызывается
- [[Общие хелперы]]
