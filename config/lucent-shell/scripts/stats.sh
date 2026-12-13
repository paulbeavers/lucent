#!/bin/sh
# The system's figures, for Sys.qml to parse: /proc/stat, /proc/meminfo and
# /proc/net/dev as they are, then what has to be looked for under /sys.
#
#     temp <millidegrees>     the CPU's; absent when it has no sensor
#     bat <percent> <status>  absent on a machine with no battery
#     ac <0|1>                absent with no mains supply
set -u

cat /proc/stat /proc/meminfo /proc/net/dev

# Neither list is in a fixed order, and thermal_zone0 can be the battery or the
# wireless card, so both are searched by name: the CPU drivers in hwmon, where
# temp1 is the whole package, then the thermal zones, the firmware's (acpitz)
# last. No match prints nothing, rather than some other part's temperature.
cpu_temp() {
    for d in /sys/class/hwmon/hwmon*; do
        read -r name 2>/dev/null < "$d/name" || continue
        case "$name" in coretemp|k10temp|zenpower|cpu_thermal) ;; *) continue ;; esac
        for t in "$d"/temp1_input "$d"/temp*_input; do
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
    read -r type 2>/dev/null < "$d/type" || continue
    # A wireless mouse or headset has a battery here too, with this scope.
    scope=System
    read -r scope 2>/dev/null < "$d/scope"
    [ "$scope" = Device ] && continue
    case "$type" in
        Battery)
            read -r capacity 2>/dev/null < "$d/capacity" || continue
            status=Unknown
            read -r status 2>/dev/null < "$d/status"
            echo "bat $capacity $status" ;;
        Mains)
            read -r online 2>/dev/null < "$d/online" && echo "ac $online" ;;
    esac
done
