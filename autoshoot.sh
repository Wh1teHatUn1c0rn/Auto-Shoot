#!/usr/bin/env bash
# Auto-Shoot: T1-T3 troubleshooting toolkit for Linux
# Author: Vuk Markovic

pause() { read -r -p "Press Enter to continue..." _; }

confirm() {
    local answer
    read -r -p "$1 Type YES to continue: " answer
    [ "$answer" = "YES" ]
}

pkg_install() {
    if command -v apt-get >/dev/null; then sudo apt-get install -y "$@"
    elif command -v dnf >/dev/null; then sudo dnf install -y "$@"
    elif command -v yum >/dev/null; then sudo yum install -y "$@"
    elif command -v pacman >/dev/null; then sudo pacman -S --noconfirm "$@"
    else echo "No supported package manager found (apt, dnf, yum, pacman)."; return 1
    fi
}

# 1. Install prerequisites
install_prerequisites() {
    echo "Installing prerequisites..."
    command -v apt-get >/dev/null && sudo apt-get update
    command -v tcpdump >/dev/null || pkg_install tcpdump
    command -v tshark >/dev/null || pkg_install tshark || pkg_install wireshark-cli
    if ! command -v mysql >/dev/null; then
        pkg_install default-mysql-client || pkg_install mysql-client || pkg_install mariadb-client
    fi
    echo "Prerequisites done."
}

# 2. Uptime and load
check_system_uptime() {
    echo "Up: $(uptime -p 2>/dev/null || uptime)"
    echo "Load average (1, 5, 15 min): $(cut -d' ' -f1-3 /proc/loadavg)"
}

# 3. Disk space, real filesystems only
check_disk_space() {
    df -h -x tmpfs -x devtmpfs -x squashfs -x overlay -x fuse.snapfuse 2>/dev/null || df -h
}

# 4. Network
check_network_connectivity() {
    echo "Pinging Google DNS (8.8.8.8)..."
    if ping -c 2 -W 2 8.8.8.8 >/dev/null 2>&1; then echo "Internet (IP): reachable."
    else echo "Internet (IP): unreachable. Check the interface, gateway and firewall."; fi
    if getent hosts www.kernel.org >/dev/null 2>&1; then echo "DNS resolution: working."
    else echo "DNS resolution: failing. Check /etc/resolv.conf or resolvectl status."; fi
}

# 5. Service status
check_service_status() {
    local service
    read -r -p "Service name (e.g. ssh, nginx, cron): " service
    [ -z "$service" ] && { echo "No service given."; return; }
    if ! command -v systemctl >/dev/null || ! systemctl list-units >/dev/null 2>&1; then
        echo "systemd is not running here; try: service $service status"; return
    fi
    if systemctl is-active --quiet "$service"; then echo "Service '$service' is running."
    else echo "Service '$service' is not running ($(systemctl is-active "$service" 2>/dev/null))."; fi
    systemctl status "$service" --no-pager -n 5 2>/dev/null | head -n 12
}

# 6. MySQL / MariaDB connectivity
test_database_connectivity() {
    local db_host db_user db_pass
    command -v mysql >/dev/null || { echo "The mysql client is not installed (option 1)."; return; }
    read -r -p "Database host: " db_host
    read -r -p "Database user: " db_user
    read -r -s -p "Database password: " db_pass
    printf '\nTesting database connectivity...\n'
    # MYSQL_PWD keeps the password out of the process list
    if MYSQL_PWD="$db_pass" mysql -h "$db_host" -u "$db_user" --connect-timeout=5 -e "SELECT VERSION();" >/dev/null 2>&1; then
        echo "Database connection successful."
    else
        echo "Database connection failed. Check host, port 3306, credentials and the user's allowed hosts."
    fi
}

# 7. Errors from the last hour
correlate_logs() {
    echo "Errors logged in the last hour (newest 50):"
    journalctl -p err --since "1 hour ago" --no-pager 2>/dev/null | tail -n 50 \
        || sudo journalctl -p err --since "1 hour ago" --no-pager | tail -n 50
}

# 8. Packet capture
capture_network_packets() {
    local iface duration file
    iface=$(ip route show default 2>/dev/null | awk '/default/ {print $5; exit}')
    read -r -p "Interface [${iface:-any}]: " answer
    iface=${answer:-${iface:-any}}
    read -r -p "Seconds to capture [30]: " duration
    [[ "$duration" =~ ^[0-9]+$ ]] || duration=30
    file="capture-$(date +%Y%m%d-%H%M%S).pcap"
    echo "Capturing on $iface for $duration seconds..."
    sudo timeout "$duration" tcpdump -i "$iface" -w "$file" >/dev/null 2>&1
    if [ -s "$file" ]; then echo "Capture saved to $file. Open it with Wireshark or: tshark -r $file"
    else echo "Nothing was captured. Check the interface name (ip link) and sudo rights."; fi
}

# 9. Repair packages and the bootloader configuration
rebuild_system_components() {
    confirm "This repairs interrupted package installs and regenerates the GRUB config." || { echo "Cancelled."; return; }
    if command -v dpkg >/dev/null; then
        sudo dpkg --configure -a
        sudo apt-get install -f -y
    fi
    if command -v update-grub >/dev/null; then sudo update-grub
    elif command -v grub2-mkconfig >/dev/null; then sudo grub2-mkconfig -o /boot/grub2/grub.cfg
    fi
    echo "Done. Filesystem checks must run on unmounted disks: boot into recovery mode and run fsck there."
}

# 10. Processes
analyze_processes() {
    echo "Top 10 processes by CPU usage:"
    ps -eo pid,user,comm,%cpu,%mem --sort=-%cpu | head -n 11
}

# 11. Remote access
test_remote_access() {
    local remote_host
    read -r -p "Remote host: " remote_host
    [ -z "$remote_host" ] && { echo "No host given."; return; }
    if timeout 5 bash -c "exec 3<>/dev/tcp/$remote_host/22" 2>/dev/null; then
        echo "TCP 22 on $remote_host: open."
        if ssh -o BatchMode=yes -o ConnectTimeout=5 "$remote_host" true 2>/dev/null; then
            echo "SSH login with your keys: works."
        else
            echo "SSH login with your keys: refused (password-only login, unknown host key, or no access)."
        fi
    else
        echo "TCP 22 on $remote_host: not reachable."
    fi
}

# 12. Audit report
generate_audit_report() {
    local report_file
    report_file="audit_report_$(date +%F_%H%M).txt"
    {
        printf 'System audit report, %s\n\n' "$(date '+%F %T')"
        printf 'Host: %s\nKernel: %s\n' "$(hostname)" "$(uname -sr)"
        printf '\nUptime:\n'; uptime
        printf '\nDisk usage:\n'; check_disk_space
        printf '\nMemory usage:\n'; free -h
        printf '\nTop processes:\n'; ps -eo pid,user,comm,%cpu,%mem --sort=-%cpu | head -n 11
        printf '\nErrors logged in the last hour:\n'
        journalctl -p err --since "1 hour ago" --no-pager 2>/dev/null | tail -n 50
    } > "$report_file"
    echo "Audit report saved to $report_file."
}

while true; do
    clear 2>/dev/null
    echo "=================================="
    echo " Auto-Shoot: T1/T2/T3 troubleshooting for Linux"
    echo "=================================="
    echo "1. Install prerequisites (sudo)"
    echo "2. System uptime"
    echo "3. Disk space"
    echo "4. Network connectivity"
    echo "5. Service status"
    echo "6. Database connectivity"
    echo "7. Error log"
    echo "8. Packet capture (sudo)"
    echo "9. Repair packages and GRUB (sudo)"
    echo "10. Top processes"
    echo "11. Remote access test (SSH)"
    echo "12. Audit report"
    echo "0. Exit"
    echo "=================================="
    read -r -p "Enter your choice: " choice || exit 0

    case $choice in
        1) install_prerequisites ;;
        2) check_system_uptime ;;
        3) check_disk_space ;;
        4) check_network_connectivity ;;
        5) check_service_status ;;
        6) test_database_connectivity ;;
        7) correlate_logs ;;
        8) capture_network_packets ;;
        9) rebuild_system_components ;;
        10) analyze_processes ;;
        11) test_remote_access ;;
        12) generate_audit_report ;;
        0) exit 0 ;;
        *) echo "Invalid choice. Pick a number from the menu." ;;
    esac
    pause
done
