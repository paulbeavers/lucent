#!/usr/bin/env bash
#
# install.sh — add Hyprland and a working desktop to a fresh Arch Linux, Fedora or
# Ubuntu install. Fedora includes Asahi Remix on Apple silicon. Ubuntu means 26.04
# or newer, and the distributions that keep its repositories.
#
# Safe to re-run: packages and services that are in place are left alone, and only
# config files that changed are touched, after backing up the old ones.
#
#   ./install.sh              install, or refresh configs if already installed
#   ./install.sh --help       all options
#
# The work is in lib/. This file has the options and the order things happen in.
set -Eeuo pipefail

SCRIPT_DIR="$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")"
readonly SCRIPT_DIR

# The scale written for each display that it divides into whole pixels; the others
# get 1. The literal is how Hyprland spells 4/3, and the fraction is what the
# arithmetic uses.
DEFAULT_SCALE=1.3333334
DEFAULT_SCALE_NUM=4
DEFAULT_SCALE_DEN=3

# For a first install only: a re-run keeps what was last picked. The theme is a file
# in config/hypr/themes/, and the wallpaper a design in wallpapers/, whose size
# follows the display.
DEFAULT_THEME=neon-blue
DEFAULT_WALLPAPER=starch-orbit

# ── options ───────────────────────────────────────────────────────────────────
DO_PACKAGES=auto        # auto | yes | no — auto skips when already provisioned
DO_CONFIGS=1
DO_AUR=0
DO_GAMING=0
DO_BLUETOOTH=1
DO_DM=auto              # auto | yes | no — auto keeps a login manager not ours
REDETECT_MONITORS=0
DRY_RUN=0
FOR_USER=""             # the account to set up, when root runs this in a chroot
SUDO=sudo

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

By default the script decides for itself what still needs doing:
  · first run          → installs packages, enables services, deploys configs
  · every run after    → detects that is done and only refreshes changed configs

  --configs-only       Never touch packages or services.
  --packages-only      Never touch dotfiles.
  --force-packages     Re-run the package and service steps even if complete.
  --redetect-monitors  Regenerate monitors.lua (otherwise a run leaves your
                       existing one alone, so hand-tuned layouts survive).
  --dry-run            Show what would change; write nothing.

  --aur                Arch only. Also build paru, an AUR helper. Off by
                       default: every package this script installs is in the
                       official repos.
  --gaming             Also install Steam, gamemode and mangohud (on Arch,
                       multilib and the 32-bit drivers too; on Ubuntu,
                       multiverse and the i386 architecture). Off by default.
  --no-bluetooth       Skip bluez/blueman.
  --login-manager      Set up our login manager — SDDM on Arch, greetd +
                       tuigreet on Fedora and Ubuntu — even if another one
                       (GDM on Fedora Workstation and Ubuntu Desktop) is
                       enabled, or the same one with a configuration of your
                       own. By default an existing one is kept as it is.
                       --greetd is the old name.
  --no-login-manager   Skip the login manager. --no-greetd is the old name.
  --for-user NAME      Run as root and configure the desktop for NAME instead
                       of the invoking user. For installers running this inside
                       a chroot, where sudo has nobody to ask for a password.
                       Not with --aur: makepkg refuses to run as root.
  -h, --help           Show this message.

Changed configs are backed up to ~/.config-backup-<timestamp>/ before being
replaced. Identical files are left alone entirely.
EOF
}

. "$SCRIPT_DIR/lib/common.sh"
. "$SCRIPT_DIR/lib/broadcom-ids.sh"
. "$SCRIPT_DIR/lib/detect.sh"
. "$SCRIPT_DIR/lib/packages.sh"
. "$SCRIPT_DIR/lib/login.sh"
. "$SCRIPT_DIR/lib/generate.sh"
. "$SCRIPT_DIR/lib/desktop.sh"

trap 'on_err "${BASH_SOURCE[0]##*/}:$LINENO" "$BASH_COMMAND"' ERR

parse_options() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --configs-only)      DO_PACKAGES=no ;;
            --packages-only)     DO_CONFIGS=0 ;;
            --force-packages)    DO_PACKAGES=yes ;;
            --redetect-monitors) REDETECT_MONITORS=1 ;;
            --dry-run)           DRY_RUN=1 ;;
            --aur)               DO_AUR=1 ;;
            --gaming)            DO_GAMING=1 ;;
            --no-bluetooth)      DO_BLUETOOTH=0 ;;
            --login-manager|--greetd)       DO_DM=yes ;;
            --no-login-manager|--no-greetd) DO_DM=no ;;
            --for-user)
                [[ -n ${2:-} ]] || die "--for-user needs the name of the account."
                FOR_USER="$2"
                shift ;;
            -h|--help)           usage; exit 0 ;;
            *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
        esac
        shift
    done
    if [[ -n $FOR_USER && $DO_AUR -eq 1 ]]; then
        die "--aur does not work with --for-user: makepkg refuses to run as root."
    fi
}

# Whose desktop this is, and what machine it runs on.
preflight() {
    local i
    step "Preflight checks"
    if [[ -n $FOR_USER ]]; then
        [[ $EUID -eq 0 ]] || die "--for-user has to run as root."
        SUDO=""
        HOME="$(awk -F: -v u="$FOR_USER" '$1==u{print $6}' /etc/passwd)"
        [[ -n $HOME ]] || die "no such user: $FOR_USER"
        export HOME
        # theme.sh and wallpaper.sh honour it, and root's is not this account's.
        unset XDG_CONFIG_HOME
        info "configuring the desktop for $FOR_USER ($HOME)"
    else
        [[ $EUID -ne 0 ]] || die "Run this as your normal user, not root, or pass --for-user NAME."
    fi
    CONFIG_DST="${XDG_CONFIG_HOME:-$HOME/.config}"
    BACKUP_DIR="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"

    ARCH="$(uname -m)"
    detect_distro
    if [[ $DISTRO != arch && $DO_AUR -eq 1 ]]; then
        warn "--aur is for Arch; ignoring it on $DISTRO_NAME"
        DO_AUR=0
    fi
    # $USER is not set inside arch-chroot.
    ok "$DISTRO_NAME ($ARCH), running as ${FOR_USER:-$(id -un)}"
    [[ $DRY_RUN -eq 0 ]] || warn "dry run — nothing will be written"

    detect_gpus
    detect_broadcom_wifi
    detect_login_manager

    step "Assessing current state"
    for i in "${!GPU_VENDORS[@]}"; do
        info "GPU:       ${GPU_VENDORS[$i]}${GPU_NAMES[$i]:+ — ${GPU_NAMES[$i]}}"
    done
    [[ -z $BCM_NAME ]] || info "wireless:  $BCM_NAME — wl"
}

unit_enabled() { systemctl is-enabled --quiet "$1" 2>/dev/null; }

# Sets MISSING_PKGS, PENDING_UNITS and SYSTEM_READY, and says what it found.
assess() {
    local p dm_configured=1
    # shellcheck source=/dev/null
    . "$SCRIPT_DIR/lib/system-$DISTRO.sh"
    choose_packages

    SYSTEM_READY=1
    MISSING_PKGS=()
    UNAVAILABLE_PKGS=()
    for p in "${WANTED[@]}"; do
        pkg_installed "$p" || MISSING_PKGS+=("$p")
    done
    assess_system

    NERD_FONTS_READY=1
    if [[ $DISTRO != arch ]] && ! nerd_fonts_present; then NERD_FONTS_READY=0; fi

    PENDING_UNITS=()
    unit_enabled NetworkManager.service || PENDING_UNITS+=(NetworkManager.service)
    if [[ $DO_BLUETOOTH -eq 1 ]] && ! unit_enabled bluetooth.service; then
        PENDING_UNITS+=(bluetooth.service)
    fi
    # Network time. Fedora and Ubuntu turn it on themselves. Two clients would fight
    # over the clock.
    if [[ $DISTRO == arch ]]; then
        local ntp=systemd-timesyncd.service unit
        for unit in systemd-timesyncd.service chronyd.service ntpd.service openntpd.service; do
            if unit_enabled "$unit"; then ntp=""; fi
        done
        [[ -z $ntp ]] || PENDING_UNITS+=("$ntp")
    fi

    if [[ $DO_DM -eq 1 ]]; then
        local conf="$GREETD_CONF"
        [[ $DISTRO == arch ]] && conf="$SDDM_CONF"
        if [[ $REPLACE_GREETD -eq 1 ]] || ! grep -qsE "$OUR_MARK" "$conf"; then dm_configured=0; fi
        if [[ $dm_configured -eq 0 ]] || ! unit_enabled "$DM_UNIT"; then SYSTEM_READY=0; fi
    fi
    if [[ ${#MISSING_PKGS[@]} -gt 0 || ${#PENDING_UNITS[@]} -gt 0 || $NERD_FONTS_READY -eq 0 ]]; then
        SYSTEM_READY=0
    fi

    # By name too: when the install step is never reached, for want of a network, the
    # count alone does not say what is missing.
    info "packages:  ${#MISSING_PKGS[@]} of ${#WANTED[@]} missing"
    [[ ${#MISSING_PKGS[@]} -eq 0 ]] || info "           ${MISSING_PKGS[*]}"
    [[ ${#UNAVAILABLE_PKGS[@]} -eq 0 ]] || info "unavailable here, skipped: ${UNAVAILABLE_PKGS[*]}"
    [[ $DISTRO == arch ]] || info "nerd fonts: $( ((NERD_FONTS_READY)) && echo installed || echo missing )"
    info "services:  ${#PENDING_UNITS[@]} pending"
    if [[ $DO_DM -eq 1 ]]; then
        info "login:     ${DM_UNIT%.service} $( ((dm_configured)) && echo configured || echo "not configured" )"
        [[ -z $OTHER_DM ]] || info "           replaces $OTHER_DM"
        [[ $REPLACE_GREETD -eq 0 ]] || info "           replaces greetd + tuigreet"
    elif [[ -n $OTHER_DM ]]; then
        info "login:     keeping $OTHER_DM (--login-manager to set up ours)"
    fi
    report_system
}

# Sets RUN_SYSTEM: whether the system phase runs at all.
decide() {
    RUN_SYSTEM=0
    case "$DO_PACKAGES" in
        yes) RUN_SYSTEM=1; info "forced: re-running the package and service steps" ;;
        no)  info "--configs-only: skipping packages and services" ;;
        auto)
            if [[ $SYSTEM_READY -eq 1 ]]; then
                ok "system already provisioned — this run only refreshes configs"
            else
                RUN_SYSTEM=1
                info "system phase needed"
            fi ;;
    esac
}

# Keeps sudo's timestamp fresh and the machine awake while the system phase runs.
# hypridle counts neither ssh nor a compiler as activity.
hold_session() {
    [[ $DRY_RUN -eq 0 ]] || return 0
    if [[ -z $FOR_USER ]]; then
        info "requesting sudo (needed for the package manager and systemd units)…"
        sudo -v || die "sudo is required."
        while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &
        SUDO_KEEPALIVE_PID=$!
        trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true' EXIT
    fi
    if command -v systemd-inhibit >/dev/null; then
        # tail ends with this script however it ends, and the lock goes with it.
        systemd-inhibit --what=sleep --who=lucent --why="installing packages" \
            tail --pid=$$ -f /dev/null >/dev/null 2>&1 &
        disown
    fi
}

enable_services() {
    local unit user_units=(pipewire.service pipewire-pulse.service wireplumber.service)
    local user_systemctl=(systemctl --user)
    step "Enabling services"
    [[ ${#PENDING_UNITS[@]} -gt 0 ]] || ok "all system units already enabled"
    for unit in "${PENDING_UNITS[@]}"; do
        run $SUDO systemctl enable "$unit"
        did "enabled $unit"
    done

    # A chroot has no session bus. Offline it writes the same links, into the
    # account's own ~/.config; --global would put them in /etc for everyone.
    if [[ -n $FOR_USER ]]; then
        user_systemctl=(env -u XDG_RUNTIME_DIR -u DBUS_SESSION_BUS_ADDRESS
                        SYSTEMD_OFFLINE=1 XDG_CONFIG_HOME="$CONFIG_DST" systemctl --user)
    fi
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would enable PipeWire's user services"
    elif "${user_systemctl[@]}" enable "${user_units[@]}" >/dev/null 2>&1; then
        ok "PipeWire user services enabled"
    else
        warn "PipeWire user services will start on first graphical login"
    fi

    run xdg-user-dirs-update
    did "XDG user directories present"
}

system_phase() {
    hold_session
    install_packages
    install_nerd_fonts
    enable_services
    setup_login_manager
}

config_phase() {
    sync_configs
    seed_defaults
    repair_owned_configs
    retire_old_configs
    hook_bashrc
    install_settings_app
    write_monitors
    write_keys
    write_lid
    write_wireless
    write_gpu
    write_keyboard
    # After the files it copies.
    if [[ $DO_DM -eq 1 && $DISTRO == arch ]] && unit_enabled sddm.service; then
        step "Login screen"
        write_greeter
    fi
    [[ $DISTRO != ubuntu ]] || fix_ubuntu_session
    apply_theme
    install_wallpapers
    write_dark_defaults
}

# Under --for-user everything was written as root. "NAME:", because the account's
# own group need not share its name.
hand_over() {
    [[ -n $FOR_USER && $DRY_RUN -eq 0 ]] || return 0
    step "Handing files to $FOR_USER"
    chown -R "$FOR_USER:" "$HOME"
    ok "$HOME"
}

nvidia_notes() {
    if gpu_has nouveau; then
        step "NVIDIA notes"
        case "$DISTRO" in
            arch)
                warn "An NVIDIA card here is older than Turing (RTX 20xx / GTX 16xx), which Arch's"
                warn "driver cannot run, so it stays on the kernel's nouveau driver and Mesa."
                info "NVIDIA's legacy drivers are in the AUR, if you want one:"
                info "    nvidia-580xx-dkms   Maxwell, Pascal, Volta (GTX 9xx / 10xx)"
                info "    nvidia-470xx-dkms   Kepler (GTX 6xx / 7xx, GT 750M)" ;;
            fedora)
                warn "Fedora does not carry the NVIDIA driver, so none was installed."
                info "It is akmod-nvidia in RPM Fusion's nonfree repository:"
                info "    https://rpmfusion.org/Howto/NVIDIA"
                info "With Secure Boot on, the module has to be signed and its key enrolled"
                info "before it will load — that page covers it." ;;
            ubuntu)
                warn "No NVIDIA driver was installed. Ubuntu packages several branches, and"
                warn "ubuntu-drivers (in ubuntu-drivers-common) knows which one a card wants:"
                info "    sudo ubuntu-drivers devices      # what this card can take"
                info "    sudo ubuntu-drivers install      # install the recommended one"
                info "With Secure Boot on, the installer generates a signing key and asks"
                info "for a password, which you then have to enrol at the blue MOK screen on"
                info "the next boot. Skip that and the module will not load." ;;
        esac
        info "Run this script again afterwards, so gpu.lua names the new driver."
    elif gpu_has nvidia && [[ $DISTRO == arch ]]; then
        step "NVIDIA notes"
        if [[ $NVIDIA_OLD -eq 1 && $NVIDIA_RUNNING -eq 0 ]]; then
            warn "An NVIDIA card here is older than Turing (RTX 20xx / GTX 16xx), and the"
            warn "installed NVIDIA driver is not running. If that is nvidia-open-dkms it never"
            warn "will. To go back to the kernel's nouveau driver, remove it and reboot:"
            info "    sudo pacman -Rns nvidia-open-dkms nvidia-utils nvidia-settings libva-nvidia-driver"
            return 0
        fi
        info "Nothing to configure: Arch turns DRM modesetting on. After rebooting,"
        info "    cat /sys/module/nvidia_drm/parameters/modeset    # expect Y"
        info "Early KMS is not set up, because it can break resume from hibernation."
        info "See https://wiki.hypr.land/Nvidia/ if you want it."
    fi
}

closing_message() {
    local lead=SUPER login
    step "Done"
    if [[ $DRY_RUN -eq 1 ]]; then
        ok "dry run: nothing was changed"
        return 0
    elif [[ $RUN_SYSTEM -eq 0 && $DO_CONFIGS -eq 1 ]]; then
        cat <<EOF

  ${C_GREEN}Configuration refreshed.${C_RESET} Packages and services were already in place.
  Hyprland applies config changes on save, so there is nothing to restart.

EOF
        return 0
    elif [[ $DO_CONFIGS -eq 0 ]]; then
        ok "packages and services are in place; run this again for the configuration"
        return 0
    fi

    if [[ $DO_DM -eq 1 && $DISTRO == arch ]]; then
        login="Log in at the login screen — it launches Hyprland for you."
    elif [[ $DO_DM -eq 1 ]]; then
        login="Log in at the tuigreet prompt — it launches Hyprland for you."
    elif [[ -n $OTHER_DM ]]; then
        login="At the ${OTHER_DM%.service} login screen, pick \"Hyprland (uwsm-managed)\" as the session."
    else
        login="Log in on a TTY and run: uwsm start hyprland-uwsm.desktop"
    fi
    # Padded to SUPER's width, so the columns line up either way.
    grep -qsE 'mod[[:space:]]*=[[:space:]]*"ALT"' "$CONFIG_DST/hypr/keys.lua" && lead="ALT  "
    cat <<EOF

  ${C_GREEN}Hyprland is installed and configured.${C_RESET}

  ${C_BLUE}Next:${C_RESET}
    1. Reboot:  ${C_DIM}sudo reboot${C_RESET}
    2. $login
    3. Press ${C_YELLOW}${lead} + slash${C_RESET} for the keybind cheatsheet.

  ${C_BLUE}Essential keys:${C_RESET}
    ${lead} + Return        terminal        ${lead} + Shift + D  launcher
    ${lead} + E             file manager    ${lead} + Q    close window
    ${lead} + 1..9          workspace       ${lead} + C/V  copy / paste
    ${lead} + Shift + S     screenshot      ${lead} + X    clipboard history
    ${lead} + Shift + E     power menu      ${lead} + Esc  lock
    ${lead} + W             wallpaper       ${lead} + Shift + T  colour theme

  ${C_BLUE}Config:${C_RESET} ~/.config/hypr/  (edits apply live)
  ${C_DIM}Re-run this script any time — it will only refresh what changed.${C_RESET}

EOF
}

main() {
    parse_options "$@"
    preflight
    assess
    decide
    if [[ $RUN_SYSTEM -eq 1 ]]; then system_phase; fi
    check_quickshell
    if [[ $DO_CONFIGS -eq 1 ]]; then config_phase; fi
    hand_over
    nvidia_notes
    if [[ $DO_CONFIGS -eq 1 ]]; then validate_config; fi
    closing_message
}

# On one line with the exit, so that an edit to this file while it runs is never read.
main "$@"; exit
