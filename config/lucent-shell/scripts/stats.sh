#!/bin/sh
# The bar's system figures, one per line, for Sys.qml to parse. Run every few
# seconds; everything here is a read of /proc or /sys, so it costs nothing.
#
#     cpu <the cpu line of /proc/stat, without the label>
#     mem <MemTotal kB> <MemAvailable kB>
#     temp <millidegrees>              the CPU's; absent when it has no sensor
#     bat <capacity> <status>          absent on a machine with no battery
#     ac <0|1>                         absent with no mains supply
set -u
read -r _ rest < /proc/stat && echo "cpu $rest"
awk '/^MemTotal:/ { t = $2 } /^MemAvailable:/ { a = $2 } END { print "mem", t, a }' /proc/meminfo
# The CPU's own sensor. Neither list is in a fixed order, and thermal_zone0 can
# be the battery or the wireless card, so both are searched by name: the CPU
# drivers in hwmon first, where the first input is the whole package, then the
# thermal zones, the firmware's (acpitz) last. No match prints nothing, rather
# than some other part's temperature.
cpu_temp() {
    for d in /sys/class/hwmon/hwmon*; do
        read -r name 2>/dev/null < "$d/name" || continue
        case "$name" in coretemp|k10temp|zenpower|cpu_thermal) ;; *) continue ;; esac
        for t in "$d"/temp*_input; do
            read -r v 2>/dev/null < "$t" && echo "temp $v" && return
        done
    done
    for want in x86_pkg_temp '*cpu*' 'soc*' acpitz; do
        for d in /sys/class/thermal/thermal_zone*; do
            read -r name 2>/dev/null < "$d/type" || continue
            # shellcheck disable=SC2254  # $want is a pattern
            case "$name" in $want) ;; *) continue ;; esac
            read -r v 2>/dev/null < "$d/temp" && echo "temp $v" && return
        done
    done
}
cpu_temp
for d in /sys/class/power_supply/*; do
    [ -r "$d/type" ] || continue
    case "$(cat "$d/type")" in
        Battery)
            [ -r "$d/capacity" ] && echo "bat $(cat "$d/capacity") $(cat "$d/status" 2>/dev/null)" ;;
        Mains)
            echo "ac $(cat "$d/online" 2>/dev/null || echo 0)" ;;
    esac
done
