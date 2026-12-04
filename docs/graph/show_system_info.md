---
aliases: ["Системная информация"]
tags: [rw-func]
тип: действие
строка: 45
файл: lib/system.sh
---
# Системная информация

`show_system_info` · `lib/system.sh` L45

Собирает сводку сам, без сторонних программ: ОС, ядро, хост, виртуализация, аптайм, процессор, нагрузка, память, swap, диск, адреса. Строки рисует `_sys_row`; `_sys_os`, `_sys_virt`, `_sys_cpu_model` использует и дашборд.

## Использует (общие хелперы)
`ui_header`, `tr_text`

## Внешние команды и файлы
`free`, `df`, `uptime`, `hostname`, `systemd-detect-virt`, `/proc/cpuinfo`, `/proc/loadavg`, `/etc/os-release`

## Откуда вызывается
- [[submenu_monitor]]
