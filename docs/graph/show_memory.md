---
aliases: ["Свободная память"]
tags: [rw-func]
тип: действие
строка: 72
файл: lib/system.sh
---
# Свободная память

`show_memory` · `lib/system.sh` L72

Показывает память: `free -h`. Запасные варианты: `vm_stat` на macOS или разбор `/proc/meminfo` через awk, если `free` отсутствует.

## Внешние команды и файлы
`free`, `vm_stat`, `/proc/meminfo`

## Откуда вызывается
- [[submenu_monitor]]
