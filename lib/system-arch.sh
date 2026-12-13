# shellcheck shell=bash
# Arch's part of the system phase: pacman.conf, pacman and the AUR helper.

# Nothing but packages and, with --gaming, multilib can be outstanding here.
MULTILIB_READY=1
assess_system() {
    if [[ $DO_GAMING -eq 1 ]] && ! grep -qE '^\[multilib\]' /etc/pacman.conf; then
        MULTILIB_READY=0
        SYSTEM_READY=0
    fi
}

report_system() {
    [[ $DO_GAMING -eq 0 ]] || info "multilib:  $( ((MULTILIB_READY)) && echo enabled || echo disabled )"
}

tweak_pacman() {
    local key="$1" line="$2"
    if grep -qE "^\s*${key}" /etc/pacman.conf; then
        ok "$key already set"
    elif grep -qE "^#\s*${key}" /etc/pacman.conf; then
        run $SUDO sed -i "s/^#\s*${key}.*/${line}/" /etc/pacman.conf
        did "enabled $key"
    else
        run $SUDO sed -i "/^\[options\]/a ${line}" /etc/pacman.conf
        did "enabled $key"
    fi
}

# True when every server pacman would use is a file:// one, as under starch's
# installer, so nothing here needs a network.
mirrors_local() {
    local servers
    servers="$(grep -E '^[[:space:]]*Server[[:space:]]*=' /etc/pacman.d/mirrorlist 2>/dev/null || true)"
    [[ -n $servers ]] && ! grep -qv 'file://' <<<"$servers"
}

install_packages() {
    step "Tuning /etc/pacman.conf"
    tweak_pacman "Color"             "Color"
    tweak_pacman "ParallelDownloads" "ParallelDownloads = 10"
    tweak_pacman "VerbosePkgLists"   "VerbosePkgLists"
    if [[ $DO_GAMING -eq 1 ]]; then
        if [[ $MULTILIB_READY -eq 1 ]]; then
            ok "multilib already enabled"
        else
            info "enabling [multilib] for 32-bit gaming libraries"
            run $SUDO sed -i '/^#\[multilib\]/,/^#Include = .*mirrorlist/ s/^#//' /etc/pacman.conf
            did "multilib enabled"
        fi
    fi

    # No sync when nothing has to be downloaded, so that enabling a service does
    # not need a network.
    if [[ ${#MISSING_PKGS[@]} -eq 0 && $DO_AUR -eq 0 && $MULTILIB_READY -eq 1 ]]; then
        step "Packages"
        ok "all ${#WANTED[@]} already installed; nothing to download"
    else
        step "Synchronising databases and updating the system"
        mirrors_local || require_network "installing packages"
        run $SUDO pacman -Syu --noconfirm
        did "system up to date"
    fi

    step "Installing packages"
    if [[ ${#MISSING_PKGS[@]} -eq 0 ]]; then
        ok "all ${#WANTED[@]} packages already installed"
    else
        info "${#MISSING_PKGS[@]} to install: ${MISSING_PKGS[*]}"
        run $SUDO pacman -S --needed --noconfirm "${MISSING_PKGS[@]}"
        did "packages installed"
    fi

    [[ $DO_AUR -eq 0 ]] || install_paru
}

# Runs it, because a paru built against an older libalpm is there but cannot start.
paru_works() { command -v paru >/dev/null && paru --version >/dev/null 2>&1; }

install_paru() {
    local build_dir
    step "AUR helper (paru)"
    require_network "building paru"
    if paru_works; then
        ok "paru already installed"
        return 0
    elif [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would build paru from the AUR"
        return 0
    fi
    if command -v paru >/dev/null; then
        warn "paru is installed but will not run — rebuilding it"
    fi
    # Not paru-bin, which is linked against whichever libalpm its author had.
    info "building paru from source (a few minutes)"
    build_dir="$(mktemp -d)"
    git clone --depth 1 https://aur.archlinux.org/paru.git "$build_dir/paru"
    ( cd "$build_dir/paru" && makepkg -src --noconfirm )
    # pacman -U, which replaces a paru-bin where makepkg -i would refuse.
    run $SUDO pacman -U --noconfirm "$build_dir"/paru/paru-*.pkg.tar.*
    rm -rf "$build_dir"
    if paru_works; then ok "paru installed"; else warn "paru built but still will not run"; fi
}
