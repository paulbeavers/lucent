# shellcheck shell=bash
# Ubuntu's part of the system phase: APT components, the Hyprland PPA, Mozilla's
# Firefox and building Quickshell, and the session fix-ups at the end. There is no
# whole-system upgrade first: apt supports partial ones.

HYPRLAND_PPA=ppa:cppiber/hyprland

# Ubuntu's own source package from the release after 26.04, which has none. Pinned
# by hash, so plain HTTP is fine.
QUICKSHELL_POOL=http://archive.ubuntu.com/ubuntu/pool/universe/q/quickshell
QUICKSHELL_DSC=quickshell_0.3.0-1build1.dsc
QUICKSHELL_SHA256=(
    "116056238d3ef045accd28d5540152b36600f4b7253fe8eee5c35ae6be92170d  quickshell_0.3.0-1build1.dsc"
    "b8718348ef6d64bc06f61674d4e9bb47bc0d043f76dc87a3b83f63d546055f3e  quickshell_0.3.0-1build1.debian.tar.xz"
    "205216575e948f23836917770473ae5fb3f980098cc706dd293833422c56b3f5  quickshell_0.3.0.orig.tar.xz"
)

# Ubuntu's firefox is a stub that installs the snap. Mozilla's repository has a real
# .deb, and the pin is what stops the stub winning with its higher version.
MOZILLA_APT_KEY=https://packages.mozilla.org/apt/repo-signing-key.gpg
MOZILLA_APT_FINGERPRINT=35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3
MOZILLA_APT_KEYRING=/etc/apt/keyrings/packages.mozilla.org.asc
MOZILLA_APT_LIST=/etc/apt/sources.list.d/mozilla.list
MOZILLA_APT_PREFS=/etc/apt/preferences.d/mozilla

apt_install() { run $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"; }

# Every package name on the machine, sorted.
dpkg_names() { dpkg-query -W -f='${Package}\n' | sort -u; }

# ── what is outstanding ───────────────────────────────────────────────────────
# True when an APT component is configured. Reads the sources, not apt-cache, which
# knows only components whose lists have been downloaded. grep exits 2 for a path
# that does not exist, and 26.04 has no sources.list, so only real ones are passed.
apt_component_enabled() {
    local where=()
    [[ -f /etc/apt/sources.list   ]] && where+=( /etc/apt/sources.list )
    [[ -d /etc/apt/sources.list.d ]] && where+=( /etc/apt/sources.list.d/ )
    [[ ${#where[@]} -gt 0 ]] || return 1
    grep -rhsE '^[[:space:]]*(Components:|deb[[:space:]])' "${where[@]}" | grep -qw -- "$1"
}

# Unpacked but never configured: an upgrade dpkg gave up on. It reports the new
# version, so hyprland_too_old cannot see it.
hyprland_half_installed() {
    local st
    st="$(dpkg-query -W -f='${db:Status-Abbrev}' -- hyprland 2>/dev/null || true)"
    [[ -n $st && $st != ii* && $st != rc* && $st != un* ]]
}

firefox_is_snap_stub() {
    [[ "$(dpkg-query -W -f='${Version}' -- firefox 2>/dev/null || true)" == *snap* ]]
}

APT_COMPONENTS_READY=1
FIREFOX_LEAVING_SNAP=0
QUICKSHELL_TO_BUILD=0
assess_system() {
    local p
    if ! quickshell_obtainable; then
        QUICKSHELL_TO_BUILD=1
        SYSTEM_READY=0
    fi

    # Ubuntu's own Hyprland satisfies the package list, and has to be replaced
    # together with the tools that share its libraries.
    if hyprland_too_old || hyprland_half_installed; then
        MISSING_PKGS+=(hyprland)
        for p in hyprlock hypridle hyprpicker hyprsunset hyprpolkitagent \
                 hyprland-guiutils xdg-desktop-portal-hyprland; do
            if pkg_installed "$p"; then MISSING_PKGS+=("$p"); fi
        done
    fi

    # Not while the snap is open: its profile has to be copied with nothing
    # writing to it.
    if firefox_is_snap_stub; then
        if pgrep -f '/snap/firefox/' >/dev/null 2>&1; then
            warn "Firefox is open, so it stays a snap for now. Close it and run this again."
        elif [[ ! -f $MOZILLA_APT_LIST ]] || [[ "$(apt_candidate_version firefox)" != *snap* ]]; then
            FIREFOX_LEAVING_SNAP=1
            MISSING_PKGS+=(firefox)
        fi
    fi

    # Most of the desktop is in universe. steam is in multiverse, and 32-bit.
    apt_component_enabled universe || APT_COMPONENTS_READY=0
    if [[ $DO_GAMING -eq 1 ]]; then
        apt_component_enabled multiverse || APT_COMPONENTS_READY=0
        dpkg --print-foreign-architectures 2>/dev/null | grep -qx i386 || APT_COMPONENTS_READY=0
    fi
    [[ $APT_COMPONENTS_READY -eq 1 ]] || SYSTEM_READY=0

    # Until universe and the PPA are on, everything from them would look
    # unavailable. install_packages filters again once they are.
    if [[ $APT_COMPONENTS_READY -eq 1 && ${#MISSING_PKGS[@]} -gt 0 ]] && hyprland_obtainable; then
        drop_unavailable
    fi
}

report_system() {
    info "apt repos: $( ((APT_COMPONENTS_READY)) && echo configured || echo "need enabling" )"
    [[ $QUICKSHELL_TO_BUILD -eq 0 ]] || info "quickshell: not packaged here, to be built"
}

# ── repositories ──────────────────────────────────────────────────────────────
ensure_add_apt_repository() {
    command -v add-apt-repository >/dev/null && return 0
    require_network "installing software-properties-common"
    run $SUDO apt-get update
    apt_install software-properties-common
    command -v add-apt-repository >/dev/null || die "add-apt-repository is not available."
}

enable_component() {
    if apt_component_enabled "$1"; then
        ok "$1 already enabled"
    else
        require_network "enabling the $1 component"
        $SUDO add-apt-repository -y "$1"
        ok "enabled $1"
    fi
}

enable_apt_components() {
    step "APT components"
    if [[ $APT_COMPONENTS_READY -eq 1 ]]; then
        ok "the components this needs are already enabled"
        return 0
    elif [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would enable universe$( ((DO_GAMING)) && echo ", multiverse and i386" )"
        return 0
    fi
    ensure_add_apt_repository
    enable_component universe
    [[ $DO_GAMING -eq 1 ]] || return 0
    enable_component multiverse
    if dpkg --print-foreign-architectures | grep -qx i386; then
        ok "i386 architecture already added"
    else
        $SUDO dpkg --add-architecture i386
        ok "added the i386 architecture (steam is 32-bit)"
    fi
}

enable_hyprland_ppa() {
    local msg
    step "Hyprland repository"
    # The PPA builds for amd64 only, so elsewhere this has to find a repository
    # added by hand, or stop. Refreshed first, so that a new one counts.
    if [[ $ARCH != x86_64 && $DRY_RUN -eq 0 ]] && ! hyprland_obtainable; then
        require_network "checking for a Hyprland build"
        run $SUDO apt-get update
    fi
    if hyprland_obtainable; then
        report_hyprland_source
    elif [[ $ARCH != x86_64 ]]; then
        msg="No Hyprland $HYPRLAND_MIN or newer for $ARCH on this Ubuntu. Lucent's config is Lua, which older builds cannot read, and ${HYPRLAND_PPA#ppa:}'s PPA builds for amd64 only. Enable a repository that has one and run this again."
        [[ $DRY_RUN -eq 1 ]] || die "$msg"
        warn "$msg"
    elif [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would enable $HYPRLAND_PPA"
    else
        require_network "enabling the Hyprland PPA"
        ensure_add_apt_repository
        $SUDO add-apt-repository -y "$HYPRLAND_PPA"
        ok "enabled the ${HYPRLAND_PPA#ppa:} PPA"
    fi
}

# The fingerprint of every key in a file, one per line.
key_fingerprints() {
    gpg --homedir "$(dirname "$1")" --show-keys --with-colons "$1" 2>/dev/null \
        | awk -F: '$1 == "fpr" { print $10 }'
}

add_mozilla_repository() {
    local tmp
    step "Firefox repository"
    if [[ -f $MOZILLA_APT_LIST ]]; then
        ok "Mozilla's APT repository is already configured"
        return 0
    elif [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would add Mozilla's APT repository"
        return 0
    fi
    require_network "adding Mozilla's APT repository"
    # These are in PKGS_BASE, which installs after this.
    if ! command -v curl >/dev/null || ! command -v gpg >/dev/null; then
        run $SUDO apt-get update
        apt_install --no-install-recommends curl ca-certificates gnupg
    fi
    tmp="$(mktemp -d)"
    if curl -fsSL --retry 3 -o "$tmp/key" "$MOZILLA_APT_KEY" \
       && [[ "$(key_fingerprints "$tmp/key")" == "$MOZILLA_APT_FINGERPRINT" ]]; then
        put_file "$MOZILLA_APT_KEYRING" < "$tmp/key"
        # The list last: it is what says this is done.
        put_file "$MOZILLA_APT_PREFS" <<'EOF'
Package: firefox*
Pin: origin packages.mozilla.org
Pin-Priority: 1000
EOF
        put_file "$MOZILLA_APT_LIST" \
            <<<"deb [signed-by=$MOZILLA_APT_KEYRING] https://packages.mozilla.org/apt mozilla main"
        ok "added Mozilla's APT repository"
    else
        warn "could not fetch Mozilla's signing key, or it is not the key Mozilla published"
        warn "Firefox will come from Ubuntu instead, as a snap"
    fi
    rm -rf "$tmp"
}

# ── packages ──────────────────────────────────────────────────────────────────
# Ubuntu's own Hyprland cannot be upgraded in place: the PPA's packages ship files
# these three still own without replacing them, and dpkg stops half way. Only with a
# good build on offer, and it covers what an earlier attempt left half installed.
remove_old_hyprland() {
    local new p old=()
    new="$(apt_candidate_version hyprland)"
    [[ -n $new ]] && version_at_least "$new" "$HYPRLAND_MIN" || return 0
    hyprland_too_old || hyprland_half_installed || return 0
    for p in hyprland libhyprcursor0 libudis86-0; do
        if dpkg-query -W -- "$p" >/dev/null 2>&1; then old+=("$p"); fi
    done
    info "replacing the old Hyprland packages: ${old[*]}"
    run $SUDO env DEBIAN_FRONTEND=noninteractive apt-get remove -y "${old[@]}"
    UBUNTU_PKGSET=""
    # Removal can take dependents with it; whatever is wanted goes back.
    for p in "${WANTED[@]}"; do
        if ! pkg_installed "$p" && [[ " ${MISSING_PKGS[*]} " != *" $p "* ]]; then
            MISSING_PKGS+=("$p")
        fi
    done
}

install_packages() {
    local extra=()
    enable_apt_components
    enable_hyprland_ppa
    add_mozilla_repository

    step "Installing packages"
    if [[ ${#MISSING_PKGS[@]} -eq 0 ]]; then
        ok "all wanted packages already installed"
    else
        require_network "installing packages"
        info "${#MISSING_PKGS[@]} to install: ${MISSING_PKGS[*]}"
        run $SUDO apt-get update
        if [[ $DRY_RUN -eq 0 ]]; then
            remove_old_hyprland
            # One name apt does not know fails the whole transaction.
            drop_unavailable
            [[ ${#UNAVAILABLE_PKGS[@]} -eq 0 ]] || warn "not available here, skipped: ${UNAVAILABLE_PKGS[*]}"
        fi
        # The stub's epoch makes Mozilla's Firefox a downgrade, which -y refuses.
        [[ $FIREFOX_LEAVING_SNAP -eq 1 ]] && extra=(--allow-downgrades)
        apt_install "${extra[@]}" "${MISSING_PKGS[@]}"
        report_installed
    fi
    refuse_old_hyprland "apt-cache policy hyprland"

    if [[ $FIREFOX_LEAVING_SNAP -eq 1 && $DRY_RUN -eq 0 ]]; then leave_firefox_snap; fi
    install_quickshell
}

# ── leaving the Firefox snap ──────────────────────────────────────────────────
# Copies the snap's profile to ~/.mozilla. Firefox uses a profile only if it is
# mapped to its own install path, and otherwise starts a new, empty one, so that
# mapping is written too: 4F96D1932A9F858E is its hash of /usr/lib/firefox.
copy_firefox_profile() {
    local src="$1" dst="$2" path
    mkdir -p "$(dirname "$dst")"
    cp -aT "$src" "$dst" || return 1
    path="$(awk -F= '
        /^\[/           { if (p != "" && d == 1) { print p; found = 1; exit }; p = ""; d = 0 }
        $1 == "Path"    { p = $2 }
        $1 == "Default" { d = $2 }
        END             { if (!found && p != "" && d == 1) print p }
    ' "$dst/profiles.ini")"
    [[ -n $path ]] || path="$(awk -F= '$1 == "Path" { print $2; exit }' "$dst/profiles.ini")"
    sed -i '/^\[Install/,/^$/d' "$dst/profiles.ini" || return 1
    printf '\n[Install4F96D1932A9F858E]\nDefault=%s\nLocked=1\n' "$path" >> "$dst/profiles.ini"
    printf '[4F96D1932A9F858E]\nDefault=%s\nLocked=1\n' "$path" > "$dst/installs.ini"
    find "$dst" -maxdepth 2 \( -name lock -o -name .parentlock \) -delete
}

leave_firefox_snap() {
    local src="$HOME/snap/firefox/common/.mozilla/firefox" dst="$HOME/.mozilla/firefox"
    step "Moving Firefox off the snap"
    if firefox_is_snap_stub; then
        warn "Mozilla's Firefox did not install, so the snap stays"
        return 0
    elif [[ -f $dst/profiles.ini || -f $HOME/.config/mozilla/firefox/profiles.ini ]]; then
        warn "a Firefox profile already exists here, so the snap and its profile stay"
        warn "when you no longer need it: sudo snap remove firefox"
        return 0
    fi
    if [[ -f $src/profiles.ini ]]; then
        if copy_firefox_profile "$src" "$dst"; then
            ok "copied your Firefox profile"
        else
            rm -rf "$dst"
            warn "could not copy the Firefox profile, so the snap stays"
            return 0
        fi
    fi
    if command -v snap >/dev/null && snap list firefox >/dev/null 2>&1; then
        # Not --purge: snapd keeps a snapshot of the old data for 31 days.
        if $SUDO snap remove firefox >/dev/null 2>&1; then
            ok "removed the Firefox snap"
        else
            warn "could not remove the Firefox snap. Try: sudo snap remove firefox"
        fi
    fi
    # A pinned dock icon names the snap's desktop file.
    if [[ -f $CONFIG_DST/lucent/dock-pinned ]]; then
        sed -i 's/^firefox_firefox/firefox/' "$CONFIG_DST/lucent/dock-pinned"
    fi
}

# ── Quickshell ────────────────────────────────────────────────────────────────
# Built as a real package, so that a later release's own replaces it. Without its
# crash handler: libcpptrace-dev is the one build dependency 26.04 lacks.
build_quickshell() {
    local dir="$1" entry f
    for entry in "${QUICKSHELL_SHA256[@]}"; do
        f="${entry##* }"
        curl -fsSL --retry 3 -o "$dir/$f" "$QUICKSHELL_POOL/$f" || return 1
    done
    ( cd "$dir" && printf '%s\n' "${QUICKSHELL_SHA256[@]}" | sha256sum -c --quiet ) || return 1
    apt_install --no-install-recommends build-essential dpkg-dev debhelper fakeroot || return 1
    ( cd "$dir" && dpkg-source --no-check -x "$QUICKSHELL_DSC" src ) || return 1
    sed -i '/libcpptrace-dev/d' "$dir/src/debian/control" || return 1
    sed -i 's|-DINSTALL_QML_PREFIX=|-DCRASH_HANDLER=OFF -DINSTALL_QML_PREFIX=|' "$dir/src/debian/rules" || return 1
    grep -q 'CRASH_HANDLER=OFF' "$dir/src/debian/rules" || return 1
    ( cd "$dir/src" && $SUDO env DEBIAN_FRONTEND=noninteractive \
        apt-get build-dep -y --no-install-recommends ./ ) || return 1
    ( cd "$dir/src" && DEB_BUILD_OPTIONS="parallel=$(nproc) nocheck" \
        dpkg-buildpackage -b -uc -us ) || return 1
    apt_install --no-install-recommends "$dir"/quickshell_*.deb
}

# Removes the compilers and headers the build brought, about a gigabyte, and only
# those: $1 lists every package from before it, and $2 the manually installed ones.
remove_build_packages() {
    comm -13 "$2" <(apt-mark showmanual | sort -u) | grep -vx quickshell \
        | xargs -r $SUDO apt-mark auto || true
    # Suggests off, or xml-core keeps debhelper.
    comm -12 <(apt-get -s -o APT::AutoRemove::SuggestsImportant=false autoremove 2>/dev/null \
                   | awk '/^Remv/{print $2}' | sed 's/:.*//' | sort -u) \
        <(comm -13 "$1" <(dpkg_names)) \
        | xargs -r $SUDO env DEBIAN_FRONTEND=noninteractive apt-get purge -y || true
}

install_quickshell() {
    local dir log built=0
    [[ $QUICKSHELL_TO_BUILD -eq 1 ]] || return 0
    # A repository enabled above can have brought one.
    if apt_candidate_exists quickshell; then
        pkg_installed quickshell || apt_install quickshell
        UBUNTU_PKGSET=""
        return 0
    fi
    step "Building Quickshell"
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would build and install $QUICKSHELL_DSC"
        return 0
    fi
    require_network "building Quickshell"
    info "26.04 does not package it. This takes several minutes."
    dir="$(mktemp -d)"
    log="$(mktemp -t lucent-quickshell-XXXXXX.log)"
    dpkg_names > "$dir/before"
    apt-mark showmanual | sort -u > "$dir/manual"
    if build_quickshell "$dir" > "$log" 2>&1; then built=1; fi
    UBUNTU_PKGSET=""
    remove_build_packages "$dir/before" "$dir/manual" >> "$log" 2>&1
    rm -rf "$dir"
    # After the clean-up, so a failure does not leave the compilers behind.
    [[ $built -eq 1 ]] \
        || die "Quickshell did not build, and lucent's bar and dock need it. The log is $log; run this again to retry."
    rm -f "$log"
    ok "built and installed quickshell"
}

# ── session fix-ups ───────────────────────────────────────────────────────────
# Ubuntu's packages enable their user services for every graphical session, GDM's
# login screen and GNOME included, and Apport turns each crash into a dialog.
# Crash reports are cleared only when a fix is first made: later ones are new.
fix_ubuntu_session() {
    local unit p masked=()

    # GNOME Shell holds the polkit agent's slot, and hyprpolkitagent crashes on
    # finding it taken. A drop-in, because an upgrade cannot undo one.
    step "Polkit agent"
    put_file /etc/systemd/user/hyprpolkitagent.service.d/10-lucent.conf <<'EOF'
# Managed by lucent/install.sh
[Unit]
ConditionEnvironment=XDG_CURRENT_DESKTOP=Hyprland
EOF
    if [[ $CHANGED -eq 0 ]]; then
        ok "hyprpolkitagent already limited to Hyprland sessions"
    else
        run $SUDO rm -f /var/crash/_usr_libexec_hyprpolkitagent.*
        did "limited hyprpolkitagent to Hyprland sessions"
    fi

    # What autostart.lua starts itself, or nothing here uses. Masked, because an
    # upgrade can enable a unit again but leaves a mask alone.
    step "Session services"
    for unit in waybar hypridle mako swaync hyprsunset; do
        [[ "$(readlink "/etc/systemd/user/$unit.service" 2>/dev/null || true)" == /dev/null ]] && continue
        run $SUDO systemctl --global mask "$unit.service" 2>/dev/null
        run $SUDO rm -f "/var/crash/_usr_bin_$unit".*
        masked+=("$unit")
    done
    if [[ ${#masked[@]} -eq 0 ]]; then
        ok "duplicate session services already masked"
    else
        did "masked: ${masked[*]}"
    fi

    # These abort when Hyprland exits under them, which is harmless. Hyprland, the
    # bar and applications still report.
    [[ -d /etc/apport ]] || return 0
    step "Crash reports"
    put_file /etc/apport/report-ignore/lucent <<'EOF'
/usr/bin/hypridle
/usr/bin/hyprlock
/usr/bin/hyprsunset
/usr/bin/start-hyprland
/usr/libexec/hyprpolkitagent
/usr/libexec/xdg-desktop-portal-hyprland
EOF
    if [[ $CHANGED -eq 0 ]]; then
        ok "session shutdown already kept out of crash dialogs"
    else
        for p in usr_bin_hypridle usr_bin_hyprlock usr_bin_hyprsunset usr_bin_start-hyprland \
                 usr_libexec_hyprpolkitagent usr_libexec_xdg-desktop-portal-hyprland; do
            run $SUDO rm -f "/var/crash/_$p".*
        done
        did "kept session shutdown out of crash dialogs"
    fi
}
