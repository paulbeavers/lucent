# shellcheck shell=bash
# Fedora's part of the system phase: the Hyprland COPR and dnf. There is no
# whole-system upgrade first: Fedora supports partial ones.

HYPRLAND_COPR=nett00n/hyprland

HYPRLAND_UPGRADE=0
assess_system() {
    if ! quickshell_obtainable; then
        die "No Quickshell package is available here, and lucent's bar and dock need it ($QUICKSHELL_MIN or newer). Fedora packages it from 44 on. If this is Fedora 44, check the network and run this again."
    fi
    # An old Hyprland counts as missing, so that the system phase runs.
    if hyprland_too_old; then
        HYPRLAND_UPGRADE=1
        MISSING_PKGS+=(hyprland)
    fi
    # Until the COPR is on, everything from it would look unavailable.
    if [[ ${#MISSING_PKGS[@]} -gt 0 ]] && hyprland_obtainable; then drop_unavailable; fi
}

report_system() { :; }

install_packages() {
    step "Hyprland repository"
    if hyprland_obtainable; then
        report_hyprland_source
    else
        require_network "enabling the Hyprland COPR"
        if ! dnf copr --help >/dev/null 2>&1; then
            run $SUDO dnf install -y 'dnf-command(copr)'
        fi
        run $SUDO dnf copr enable -y "$HYPRLAND_COPR"
        did "enabled the $HYPRLAND_COPR COPR"
    fi

    step "Installing packages"
    if [[ ${#MISSING_PKGS[@]} -eq 0 ]]; then
        ok "all wanted packages already installed"
    else
        require_network "installing packages"
        info "${#MISSING_PKGS[@]} to install: ${MISSING_PKGS[*]}"
        run $SUDO dnf install -y --skip-unavailable "${MISSING_PKGS[@]}"
        # install leaves an installed package where it is; upgrade moves it.
        if [[ $HYPRLAND_UPGRADE -eq 1 ]]; then run $SUDO dnf upgrade -y 'hyprland*'; fi
        report_installed
    fi
    refuse_old_hyprland "dnf list --showduplicates hyprland"
}
