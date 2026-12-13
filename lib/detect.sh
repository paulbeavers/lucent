# shellcheck shell=bash
# What this machine is: the distribution, the VM, the graphics cards, the Broadcom
# wireless and the login manager.

SYSFS=/sys

# ── distribution ──────────────────────────────────────────────────────────────
# Sets DISTRO to arch, fedora or ubuntu. ID_LIKE counts, so the Ubuntu-based
# distributions that keep its repositories come out as ubuntu.
DISTRO=""
DISTRO_NAME=""
detect_distro() {
    local ids="" NAME="" ID="" ID_LIKE="" UBUNTU_CODENAME="" VERSION_CODENAME=""
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        ids=" $ID $ID_LIKE "
    fi
    case "$ids" in
        *" arch "*)   DISTRO=arch ;;
        *" fedora "*) DISTRO=fedora ;;
        *" ubuntu "*) DISTRO=ubuntu ;;
        *)            [[ ! -f /etc/arch-release ]] || DISTRO=arch ;;
    esac
    case "$DISTRO" in
        arch)   command -v pacman  >/dev/null || die "pacman not found." ;;
        fedora) command -v dnf     >/dev/null || die "dnf not found." ;;
        ubuntu) command -v apt-get >/dev/null || die "apt-get not found."
                check_ubuntu_release "${UBUNTU_CODENAME:-$VERSION_CODENAME}" ;;
        *)      die "This script targets Arch Linux, Fedora or Ubuntu." ;;
    esac
    DISTRO_NAME="${NAME:-Arch Linux}"
}

# Refuse an Ubuntu that is too old: before 26.04 no repository has a Hyprland that
# reads the Lua config, and 24.04 has no swayosd, so the volume keys would be dead.
# By codename, because a derivative has a VERSION_ID of its own. Every older
# release is listed, so one that is not can only be newer.
check_ubuntu_release() {
    case "$1" in
        jammy|lunar|mantic|noble|oracular|plucky|questing)
            die "this Ubuntu ($1) is too old: lucent needs 26.04 or newer." ;;
        resolute) ;;
        "") warn "no UBUNTU_CODENAME in /etc/os-release; assuming 26.04 or newer" ;;
        *)  warn "unrecognised Ubuntu release '$1'; assuming it is newer than 26.04" ;;
    esac
}

# ── virtual machine ───────────────────────────────────────────────────────────
# --vm, because without it a chroot answers container-other, whatever it runs on,
# and starch's installer runs this in one.
VIRT="$(systemd-detect-virt --vm 2>/dev/null || true)"

# A VM whose host is a Mac: Parallels, UTM (qemu or apple) and VMware Fusion. The
# host keeps Command and draws its own pointer over the guest. QEMU on a Linux host
# reports kvm. VMware Workstation cannot be told apart from Fusion.
mac_vm() {
    case "$VIRT" in parallels|qemu|apple|vmware) return 0 ;; *) return 1 ;; esac
}

# ── graphics cards ────────────────────────────────────────────────────────────
# GPU_VENDORS gets one name per kind of card: amd, intel, intel-old, nvidia (on
# NVIDIA's driver), nouveau, virtual, apple, soc or unknown.
GPU_VENDORS=()
GPU_NAMES=()

gpu_has() {
    local v
    for v in "${GPU_VENDORS[@]}"; do
        [[ $v == "$1" ]] && return 0
    done
    return 1
}

# lspci's name for a device, or nothing: a minimal install has no lspci.
pci_name() {
    command -v lspci >/dev/null || return 0
    lspci -d "${1#0x}:${2#0x}" 2>/dev/null | head -1 | cut -d: -f3- | sed 's/^ *//' || true
}

# The ID ranges intel-media-driver does not know: every Intel generation before
# Broadwell, so Haswell in the 2013 MacBooks too, and the Cherry Trail and Braswell
# Atoms (0x22b?).
intel_without_ihd() {
    case "$1" in
        0x00??|0x01??|0x04??|0x0a??|0x0c??|0x0d??|0x0f??|0x22b?|0x2[579ae]??|0x35??|0xa0??) return 0 ;;
    esac
    return 1
}

# The open kernel modules start at Turing, whose IDs start at 0x1e00. Everything
# older, Volta included, is below that.
NVIDIA_OLD=0
NVIDIA_RUNNING=0
note_nvidia() {
    (( $1 < 0x1e00 )) && NVIDIA_OLD=1
    [[ "$(basename "$(readlink "$2/driver" 2>/dev/null || true)")" == nvidia ]] && NVIDIA_RUNNING=1
    return 0
}

# An NVIDIA kernel module package from any branch: all of them provide this name.
nvidia_module_installed() {
    [[ $DISTRO == arch ]] && pacman -T NVIDIA-MODULE >/dev/null 2>&1
}

# Whether NVIDIA's driver or nouveau runs the cards. A driver that is already there
# is kept. Otherwise only Arch gets one, and only when every card can run it:
# nvidia-utils blacklists nouveau, so an older card would go dark.
nvidia_vendor() {
    if [[ $NVIDIA_RUNNING -eq 1 ]] || nvidia_module_installed \
       || [[ $DISTRO == arch && $NVIDIA_OLD -eq 0 ]]; then
        echo nvidia
    else
        echo nouveau
    fi
}

detect_gpus() {
    local dev card vendor id driver name v
    for dev in "$SYSFS"/class/drm/card*/device; do
        card="$(basename "$(dirname "$dev")")"
        [[ $card == *-* ]] && continue      # a connector, card1-DP-3

        if [[ -r $dev/vendor ]]; then
            vendor="$(cat "$dev/vendor")"
            id="$(cat "$dev/device")"
            case "$vendor" in
                0x1002) v=amd ;;
                0x8086) v=intel; intel_without_ihd "$id" && v=intel-old ;;
                0x10de) v=nvidia; note_nvidia "$id" "$dev" ;;
                0x1af4|0x15ad|0x1234) v=virtual ;;     # virtio, VMware, QEMU
                *)      v=unknown ;;
            esac
            name="$(pci_name "$vendor" "$id")"
        else
            # An ARM machine's GPU is usually not on PCI, so the driver names it.
            # Cards that only drive a display (apple-drm, simpledrm) do not count.
            driver="$(basename "$(readlink -f "$dev/driver" 2>/dev/null || true)")"
            case "$driver" in
                asahi)                                   v=apple ;;
                panfrost|panthor|lima|v3d|msm|etnaviv)   v=soc ;;
                virtio_gpu|virtio-gpu)                   v=virtual ;;
                *) continue ;;
            esac
            name="$(tr '\0' '\n' < "$dev/of_node/compatible" 2>/dev/null | head -1 || true)"
            name="${name:-$driver} ($driver driver)"
        fi

        gpu_has "$v" && continue
        GPU_VENDORS+=("$v")
        GPU_NAMES+=("$name")
    done

    [[ ${#GPU_VENDORS[@]} -gt 0 ]] || GPU_VENDORS=(unknown)
    if gpu_has nvidia; then
        GPU_VENDORS=("${GPU_VENDORS[@]/#nvidia/$(nvidia_vendor)}")
    fi
}

# ── Broadcom wireless ─────────────────────────────────────────────────────────
# BCM_NAME is a card that needs the wl driver. BCM_SEEN lists the IDs of cards that
# do not, which wl has to be kept away from.
BCM_NAME=""
BCM_SEEN=""

detect_broadcom_wifi() {
    local dev id
    for dev in "$SYSFS"/bus/pci/devices/*; do
        [[ -r $dev/vendor && "$(cat "$dev/vendor")" == 0x14e4 ]] || continue
        [[ "$(cat "$dev/class")" == 0x0280* ]] || continue      # not Ethernet
        id="$(cat "$dev/device")"
        if [[ " ${WL_IDS[*]} " != *" $id "* ]]; then
            BCM_SEEN="${BCM_SEEN}${BCM_SEEN:+ }${id#0x}"
            continue
        fi
        BCM_NAME="$(pci_name 0x14e4 "$id")"
        BCM_NAME="${BCM_NAME:-Broadcom device ${id#0x}}"
        return 0
    done
}

# ── login manager ─────────────────────────────────────────────────────────────
# Ours is SDDM on Arch, and greetd with tuigreet on Fedora and Ubuntu.
GREETD_CONF=/etc/greetd/config.toml
SDDM_CONF=/etc/sddm.conf.d/10-lucent.conf

# Files written before the project was renamed carry the second name.
OUR_MARK='Managed by (lucent|hyprland-setup)'

# Whether the enabled login manager, $1, is the one lucent set up. The same program
# with someone else's configuration is theirs. A greetd still on its package's
# agreety config is not: Ubuntu enables greetd as it installs it, so a run that
# stopped there has to be able to finish.
dm_is_ours() {
    [[ $1 == "$DM_UNIT" ]] || return 1
    if [[ $DM_UNIT == sddm.service ]]; then
        grep -qsE "$OUR_MARK" "$SDDM_CONF"
    else
        grep -qsE "$OUR_MARK|agreety --cmd [^ \"]*/(ba)?sh\"" "$GREETD_CONF"
    fi
}

# Settles DO_DM to 1 or 0, and OTHER_DM to a login manager that is not ours. That
# one is kept unless --login-manager was given: it lists Hyprland's sessions too,
# and only one unit can hold the display-manager.service alias.
REPLACE_GREETD=0
detect_login_manager() {
    DM_UNIT=greetd.service
    [[ $DISTRO == arch ]] && DM_UNIT=sddm.service
    OTHER_DM="$(readlink /etc/systemd/system/display-manager.service 2>/dev/null || true)"
    OTHER_DM="${OTHER_DM##*/}"
    dm_is_ours "$OTHER_DM" && OTHER_DM=""

    if [[ $DO_DM == yes ]]; then
        [[ $OTHER_DM == "$DM_UNIT" ]] && OTHER_DM=""
        # lucent set up greetd on Arch once. Asked for SDDM, it removes its own.
        if [[ $DISTRO == arch && $OTHER_DM == greetd.service ]] && grep -qsE "$OUR_MARK" "$GREETD_CONF"; then
            REPLACE_GREETD=1
            OTHER_DM=""
        fi
    fi

    case "$DO_DM" in
        auto) if [[ -n $OTHER_DM ]]; then DO_DM=0; else DO_DM=1; fi ;;
        yes)  DO_DM=1 ;;
        no)   DO_DM=0 ;;
    esac
}
