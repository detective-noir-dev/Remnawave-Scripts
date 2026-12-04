#!/bin/bash
# lib/system.sh — Системная информация, память, htop, подменю мониторинга
# Подключается из scripts.sh через load_modules; сам по себе не запускается.

# ====== СИСТЕМНЫЕ ДАННЫЕ ======
# общие для дашборда и экрана «Системная информация»
_sys_os() {
    local name=""
    # os-release читаем в подоболочке: он перезаписал бы глобальный VERSION
    # shellcheck disable=SC1091
    [ -f /etc/os-release ] && name=$(. /etc/os-release 2>/dev/null && echo "${PRETTY_NAME:-Linux}")
    echo "${name:-$(uname -s)}"
}

_sys_virt() {
    command -v systemd-detect-virt >/dev/null 2>&1 || { echo "N/A"; return 0; }
    local vt
    vt=$(systemd-detect-virt 2>/dev/null)
    case "$vt" in
        kvm|qemu) echo "KVM" ;;
        lxc)      echo "LXC" ;;
        openvz)   echo "OpenVZ" ;;
        none)     echo "bare metal" ;;
        *)        echo "${vt:-unknown}" ;;
    esac
}

_sys_cpu_model() {
    local model
    model=$(grep -m1 "model name" /proc/cpuinfo 2>/dev/null \
        | sed 's/.*: //;s/(R)//g;s/(TM)//g;s/  */ /g;s/ @.*//;s/^ //;s/ $//')
    echo "${model:-N/A}"
}

# _sys_row КЛЮЧ ЗНАЧЕНИЕ — строка «подпись  значение»
_sys_row() {
    local label len
    label=$(tr_text "$1")
    # длина в буквах при любой локали: байты-продолжения UTF-8 не считаем
    len=$(printf '%s' "$label" | LC_ALL=C tr -d '\200-\277' | wc -c)
    printf '  %b%s%b%*s%s\n' "$CYAN" "$label" "$NC" "$(( 16 - len ))" "" "${2:-N/A}"
}

# ====== ФУНКЦИЯ: СИСТЕМНАЯ ИНФА ======
show_system_info() {
    local ram="" swap="" disk uptime_str load ip

    if command -v free >/dev/null 2>&1; then
        ram=$(free -h 2>/dev/null | awk '/^Mem:/{print $3 " / " $2}')
        swap=$(free -h 2>/dev/null | awk '/^Swap:/{print $3 " / " $2}')
    fi
    disk=$(df -h / 2>/dev/null | awk 'NR==2{print $3 " / " $2 " (" $5 ")"}')
    uptime_str=$(uptime -p 2>/dev/null | sed 's/^up //')
    load=$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null)
    ip=$(hostname -I 2>/dev/null | awk '{$1=$1; print}')

    ui_header "$(tr_text GROUP_MONITOR)" "$(tr_text SUB_SYSINFO)"
    _sys_row SYS_OS "$(_sys_os)"
    _sys_row SYS_KERNEL "$(uname -r)"
    _sys_row SYS_HOST "$(uname -n)"
    _sys_row SYS_VIRT "$(_sys_virt)"
    _sys_row SYS_UPTIME "$uptime_str"
    _sys_row SYS_CPU "$(_sys_cpu_model) × $(nproc 2>/dev/null || echo "?")"
    _sys_row SYS_LOAD "$load"
    _sys_row SYS_RAM "$ram"
    _sys_row SYS_SWAP "$swap"
    _sys_row SYS_DISK "$disk"
    _sys_row SYS_IP "$ip"
}

# ====== ПОКАЗАТЬ СВОБОДНУЮ ПАМЯТЬ ======
show_memory() {
    ui_header "$(tr_text GROUP_MONITOR)" "$(tr_text SUB_MEMORY)"

    if command -v free >/dev/null 2>&1; then
        free -h
    elif [[ "$OSTYPE" == "darwin"* ]]; then
        vm_stat | perl -ne '/page size of (\d+)/ and $size=$1; /Pages\s+([^:]+)[^\d]+(\d+)/ and printf("%-16s % 16.2f MB\n", "$1:", $2 * $size / 1048576);'
    elif [ -f /proc/meminfo ]; then
        awk '/MemTotal|MemFree|MemAvailable|Buffers|Cached/ {printf "%-20s: %10s kB\n", $1, $2}' /proc/meminfo
    else
        echo -e "${RED}❌ $(tr_text SYS_MEM_UNKNOWN)${NC}"
    fi
}

# ====== ЗАПУСК HTOP ======
launch_htop() {
    if ! command -v htop >/dev/null 2>&1; then
        echo -e "${YELLOW}⚠️  $(tr_text HTOP_MISSING)${NC}"
        if ! ui_confirm "$(tr_text HTOP_INSTALL_ASK)"; then
            echo -e "${YELLOW}$(tr_text CANCEL_DEL)${NC}"
            ui_pause
            return 0
        fi
        loading_bar & pid=$!
        pkg_install htop &>/dev/null
        kill $pid >/dev/null 2>&1; wait $pid 2>/dev/null; tput cnorm
        echo
    fi

    if command -v htop >/dev/null 2>&1; then
        echo -e "${GREEN}🚀 $(tr_text HTOP_LAUNCH)${NC}"
        sleep 1
        htop
    else
        echo -e "${RED}❌ $(tr_text HTOP_FAIL)${NC}"
        ui_pause
    fi
}

# ====== ПОДМЕНЮ 2: Resource Monitor ======
submenu_monitor() {
    while true; do
        show_banner
        ui_header "$(tr_text GROUP_MONITOR)"
        
        ui_item 1 "$(tr_text SUB_MEMORY)"
        ui_item 2 "$(tr_text SUB_HTOP)"
        ui_item 3 "$(tr_text SUB_SYSINFO)"
        ui_back
        read -rp "> " choice || exit 0
        
        case $choice in
            1) show_banner; show_memory; echo; ui_pause ;;
            2) show_banner; launch_htop ;;
            3) show_banner; show_system_info; echo; ui_pause ;;
            0) break ;;
            *) echo -e "${RED}$(tr_text ERR_CHOICE)${NC}"; sleep 1 ;;
        esac
    done
}
