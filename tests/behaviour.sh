#!/bin/bash
# Проверки поведения: спиннер, UI-функции, тексты из словаря, системная информация, обновление.
# Без внешних зависимостей. Запуск: bash tests/behaviour.sh (его же вызывает tests/run.sh)
# shellcheck disable=SC1090,SC2034,SC2030,SC2031  # переменные читают подключаемые модули, подоболочки намеренные
cd "$(dirname "$0")/.." || exit 1
fail=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fail=1; }
# check "описание" команда... — команда выполняется в подоболочке, её вывод показывается только при провале
check() {
    local desc="$1" out
    shift
    if out=$("$@" 2>&1); then ok "$desc"; else bad "$desc"; printf '%s\n' "$out" | tail -n 8 | sed 's/^/       /'; fi
}

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# окружение, в котором модули подключаются по отдельности; словарь заменён на «КЛЮЧ аргументы»
load() {
    RED='\e[31m'; GREEN='\e[32m'; YELLOW='\e[33m'; BLUE=''; CYAN=''; MAGENTA=''; NC='\e[0m'; BOLD=''; DIM=''; SUDO=''
    DATA_DIR="$tmp/data"; CONFIG_DIR="$tmp/cfg"; CONFIG_FILE="$CONFIG_DIR/config"; LANG_FILE="$CONFIG_DIR/lang.conf"
    VERSION=1.0.0; LANG_SET=en; REPO_URL="https://example.invalid/repo/main"
    tr_text() { echo "$*"; }
    local m
    for m in "$@"; do
        # shellcheck disable=SC1090
        source "lib/$m.sh"
    done
}

# ---- спиннер ----
t_spinner_stops_with_parent() {
    # скрипт умирает, не остановив крутилку (как при Ctrl+C): она должна выйти сама
    bash -c '
        tr_text() { echo "[%s]"; }
        tput() { :; }
        source <(sed -n "/^loading_bar() {/,/^}/p" scripts.sh)
        loading_bar >/dev/null 2>&1 &
        echo $! > "$1"
        sleep 0.4
    ' _ "$tmp/spin.pid"
    local pid
    pid=$(cat "$tmp/spin.pid")
    sleep 1
    # в контейнерах CI PID 1 не подбирает осиротевшие процессы: завершившийся остаётся зомби (Z),
    # а kill -0 для него успешен, поэтому смотрим ещё и состояние
    local state=""
    # /proc/PID/stat: «PID (имя) СОСТОЯНИЕ ...»
    [ -r "/proc/$pid/stat" ] && read -r state < "/proc/$pid/stat" 2>/dev/null
    state=${state##*') '}
    state=${state%% *}
    if kill -0 "$pid" 2>/dev/null && [ "$state" != "Z" ]; then
        kill "$pid" 2>/dev/null
        echo "крутилка $pid пережила родителя (состояние: ${state:-неизвестно})"
        return 1
    fi
}
check "спиннер завершается вместе со скриптом" t_spinner_stops_with_parent

# ---- ui_confirm ----
t_confirm_answers() (
    load common
    local a
    for a in y Y д Д; do
        printf '%s\n' "$a" | ui_confirm "q" 2>/dev/null || { echo "«$a» должно быть согласием"; exit 1; }
    done
    for a in n N "" yes x; do
        printf '%s\n' "$a" | ui_confirm "q" 2>/dev/null && { echo "«$a» не должно быть согласием"; exit 1; }
    done
    ui_confirm "q" 2>/dev/null </dev/null && { echo "EOF не должен быть согласием"; exit 1; }
    exit 0
)
check "ui_confirm: согласие только по y/д" t_confirm_answers

t_confirm_colors() (
    load common
    out=$(echo n | ui_confirm "Remove it?" 2>&1)
    want=$(printf '(\e[32my\e[0m/\e[31mn\e[0m)')
    case "$out" in
        *"Remove it?"*"$want"*) ;;
        *) printf 'подсказка: %q\n' "$out"; exit 1 ;;
    esac
)
check "ui_confirm: y зелёный, n красный" t_confirm_colors

t_service_line() (
    load common
    RED=''; GREEN=''; NC=''
    _svc_state() { echo inactive; }
    [[ "$(ui_service danted)" == *"danted: SVC_INACTIVE"* ]] || { echo "нет строки состояния"; exit 1; }
    _svc_state() { return 1; }
    [ -z "$(ui_service danted)" ] || { echo "строка для неустановленной службы"; exit 1; }
)
check "ui_service: состояние службы или ничего" t_service_line

# ---- заголовки и пункты ----
t_header_and_items() (
    load common
    RED=''; GREEN=''; YELLOW=''; NC=''
    out=$(ui_header "Main" "Server" "Hysteria2")
    [[ "$out" == *"Main › Server › Hysteria2"* ]] || { echo "крошки: $out"; exit 1; }
    out=$(ui_item 3 "Config")
    [[ "$out" == *"[3] Config"* ]] || { echo "пункт: $out"; exit 1; }
    out=$(ui_back)
    [[ "$out" == *"[0] MENU_BACK"* ]] || { echo "назад: $out"; exit 1; }
)
check "ui_header, ui_item, ui_back" t_header_and_items

t_item_danger() (
    load common
    [[ "$(ui_item 2 Remove danger)" == *$'\e[31m'2* ]] || { echo "опасный пункт не красный"; exit 1; }
    [[ "$(ui_item 2 Remove)" != *$'\e[31m'* ]] || { echo "обычный пункт красный"; exit 1; }
)
check "ui_item: опасный пункт красный" t_item_danger

# ---- единый стиль в коде ----
no_match() {
    local pattern="$1"; shift
    if grep -nE "$pattern" "$@"; then return 1; fi
    return 0
}
check "(y/n) рисует только ui_yn, а не словари" no_match '\([yY]/[nN]\)' lang/ru.sh lang/en.sh
check "подтверждения идут через ui_confirm" no_match '=~ \^\[YyДд\]\$' lib/*.sh
check "ожидание Enter идёт через ui_pause" no_match 'read -rp "\$\(tr_text PRESS_ENTER\)"' lib/cleaner.sh lib/dante.sh lib/firewall.sh lib/hy2.sh lib/ids.sh lib/maintenance.sh lib/memory.sh lib/scanner.sh lib/server.sh lib/system.sh lib/thirdparty.sh lib/warp.sh lib/menus.sh
check "старые рамки и заголовки заменены" no_match '╔|print_submenu_header' scripts.sh lib/*.sh

# ---- тексты из словаря ----
t_update_notice_translated() (
    load common
    source <(sed -n "/^auto_check_update() {/,/^}/p" scripts.sh)
    curl() { echo 9.9.9; }
    out=$(auto_check_update)
    [[ "$out" == *"UPDATE_NOTICE 9.9.9 1.0.0"* ]] || { echo "$out"; exit 1; }
)
check "уведомление об обновлении берётся из словаря" t_update_notice_translated
check "в system.sh нет зашитых английских фраз" no_match "echo.*(Install|install|Memory|memory|Launching|Could not|Cannot)[ a-z]" lib/system.sh
check "neofetch больше не используется" no_match 'neofetch' scripts.sh lib/*.sh

# ---- системная информация ----
t_sysinfo() (
    load common system
    out=$(show_system_info </dev/null) || { echo "код возврата"; exit 1; }
    for key in SYS_OS SYS_KERNEL SYS_CPU SYS_RAM SYS_DISK SYS_UPTIME; do
        [[ "$out" == *"$key"* ]] || { echo "нет строки $key:"; echo "$out"; exit 1; }
    done
)
check "системная информация собирается без сторонних программ" t_sysinfo

t_sysinfo_aligned() (
    load common system
    CYAN=''; NC=''
    # без UTF-8 локали bash считает байты: русские подписи не должны из-за этого разъезжаться
    export LC_ALL=C
    tr_text() { case "$1" in A) echo "ОС" ;; B) echo "Виртуализация" ;; esac; }
    a=$(_sys_row A value); b=$(_sys_row B value)
    width() { printf '%s' "${1%value}" | LC_ALL=C tr -d '-¿' | wc -c; }
    [ "$(width "$a")" -eq "$(width "$b")" ] || { printf '%s
%s
' "$a" "$b"; exit 1; }
)
check "системная информация: значения в одном столбце" t_sysinfo_aligned

# ---- обновление по тегу релиза ----
# fake_release КАТАЛОГ — «репозиторий»: main/version.txt и файлы тега v9.9.9 с SHA256SUMS
fake_release() {
    local root="$1" tag="$1/v9.9.9" f
    mkdir -p "$root/main" "$tag/lang" "$tag/lib"
    echo 9.9.9 > "$root/main/version.txt"
    cp uninstall.sh countries.csv "$tag/"
    cp lang/*.sh "$tag/lang/"
    cp lib/*.sh "$tag/lib/"
    printf '#!/bin/bash\necho NEW\n' > "$tag/scripts.sh"
    echo 9.9.9 > "$tag/version.txt"
    (
        cd "$tag" || exit 1
        sha256sum scripts.sh uninstall.sh countries.csv version.txt lang/*.sh lib/*.sh | sed 's/ \*/  /' > SHA256SUMS
    )
}
# run_update КАТАЛОГ — check_update на «установленной» копии; curl берёт файлы из КАТАЛОГ
run_update() (
    local root="$1"
    load common maintenance
    RELEASE_ROOT="$root"
    SCRIPT_PATH="$root/bin/rw-scripts"
    LANG_DIR="$DATA_DIR/lang"; LIB_DIR="$DATA_DIR/lib"
    rm -rf "$DATA_DIR"; mkdir -p "$DATA_DIR/lib" "$root/bin"
    cp lib/pkg.sh "$LIB_DIR/"
    echo 1.0.0 > "$DATA_DIR/version.txt"
    printf '#!/bin/bash\necho OLD\n' > "$SCRIPT_PATH"; chmod +x "$SCRIPT_PATH"
    loading_bar() { :; }
    tput() { :; }
    curl() {
        local url="" out=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -o) out="$2"; shift ;;
                http*) url="$1" ;;
            esac
            shift
        done
        echo "$url" >> "$RELEASE_ROOT/urls"
        local file="$RELEASE_ROOT/${url#https://example.invalid/repo/}"
        if [ -n "$out" ]; then cp "$file" "$out"; else cat "$file"; fi
    }
    printf 'y\n\n' | check_update
)
t_update_from_tag() {
    local root="$tmp/rel-ok"
    fake_release "$root"
    run_update "$root" >/dev/null 2>&1
    [ "$("$root/bin/rw-scripts")" = "NEW" ] || { echo "скрипт не обновился"; return 1; }
    local from_main
    from_main=$(grep '/main/' "$root/urls" | grep -v '/main/version.txt$')
    [ -z "$from_main" ] || { echo "файлы качаются из main: $from_main"; return 1; }
}
check "обновление берёт файлы из тега релиза" t_update_from_tag

t_update_rejects_bad_checksum() {
    local root="$tmp/rel-bad"
    fake_release "$root"
    echo "# подмена" >> "$root/v9.9.9/lib/common.sh"
    run_update "$root" >/dev/null 2>&1
    [ "$("$root/bin/rw-scripts")" = "OLD" ] || { echo "повреждённая загрузка установлена"; return 1; }
}
check "обновление с неверной контрольной суммой отменяется" t_update_rejects_bad_checksum

exit $fail
