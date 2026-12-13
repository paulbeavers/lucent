# shellcheck shell=bash
# Which packages this machine needs, which it has, and which it can get.

# Neither Fedora nor Ubuntu packages a Hyprland that reads the Lua config, which
# starts at this version. Ubuntu 26.04's own is 0.53.3: it ignores hyprland.lua and
# shows a black screen and a pointer.
HYPRLAND_MIN=0.55
# The oldest API lucent-shell is written against, which is Fedora 44's.
QUICKSHELL_MIN=0.2.1

# Headers for every installed kernel, which a DKMS module needs to build. dkms
# lists them as optional, so without them nothing is built and nothing says so.
kernel_headers() {
    pacman -Qq 2>/dev/null | grep -xE 'linux|linux-lts|linux-zen|linux-hardened' \
        | sed 's/$/-headers/' || true
}

# Sets WANTED to every package this run is responsible for.
WANTED=()
choose_packages() {
    local v headers=()
    # shellcheck source=/dev/null
    . "$SCRIPT_DIR/lib/packages-$DISTRO.sh"
    [[ $DISTRO == arch ]] && mapfile -t headers < <(kernel_headers)

    for v in "${GPU_VENDORS[@]}"; do
        case "$v" in
            amd)       PKGS_GPU+=( "${PKGS_GPU_AMD[@]}" );       PKGS_GPU32+=( "${PKGS_GPU32_AMD[@]}" ) ;;
            intel)     PKGS_GPU+=( "${PKGS_GPU_INTEL[@]}" );     PKGS_GPU32+=( "${PKGS_GPU32_INTEL[@]}" ) ;;
            intel-old) PKGS_GPU+=( "${PKGS_GPU_INTEL_OLD[@]}" ); PKGS_GPU32+=( "${PKGS_GPU32_INTEL[@]}" ) ;;
            nvidia)
                # Another branch of the driver conflicts with ours, and is the user's.
                if ! nvidia_module_installed || pkg_installed nvidia-open-dkms; then
                    PKGS_GPU+=( "${PKGS_GPU_NVIDIA[@]}" "${headers[@]}" )
                    PKGS_GPU32+=( "${PKGS_GPU32_NVIDIA[@]}" )
                fi ;;
            virtual)   PKGS_GPU+=( "${PKGS_GPU_VIRTUAL[@]}" ) ;;
            unknown)   PKGS_GPU+=( "${PKGS_GPU_UNKNOWN[@]}" ) ;;
        esac
    done

    WANTED=(
        "${PKGS_BASE[@]}" "${PKGS_GPU[@]}" "${PKGS_AUDIO[@]}" "${PKGS_HYPRLAND[@]}"
        "${PKGS_DESKTOP[@]}" "${PKGS_FONTS[@]}" "${PKGS_THEME[@]}" "${PKGS_SHELL[@]}"
        "${PKGS_APPS[@]}"
    )
    if [[ $DO_DM -eq 1 ]]; then WANTED+=( "${PKGS_LOGIN[@]}" ); fi
    if [[ $DO_BLUETOOTH -eq 1 ]]; then WANTED+=( "${PKGS_BLUETOOTH[@]}" ); fi
    if [[ $DO_GAMING -eq 1 ]]; then WANTED+=( "${PKGS_GAMING[@]}" "${PKGS_GPU32[@]}" ); fi
    if [[ -n $BCM_NAME ]]; then WANTED+=( "${PKGS_BROADCOM[@]}" "${headers[@]}" ); fi
}

# ── what is installed ─────────────────────────────────────────────────────────
# Every package on an Ubuntu machine and everything they provide, in one string:
# one pass over dpkg's database costs the same as one lookup. Empty it after
# installing anything. ${Package}, because ${binary:Package} appends :i386.
UBUNTU_PKGSET=""
ubuntu_pkgset() {
    [[ -n $UBUNTU_PKGSET ]] && return 0
    UBUNTU_PKGSET=" $(dpkg-query -W -f='${db:Status-Status} ${Package} ${Provides}\n' 2>/dev/null \
        | sed -n 's/^installed //p' \
        | tr ',' ' ' | sed 's/([^)]*)//g' | tr '\n' ' ' | tr -s ' ') "
}

# True when a package, or something that provides it, is installed.
pkg_installed() {
    case "$DISTRO" in
        fedora)
            rpm -q --quiet "$1" 2>/dev/null || rpm -q --quiet --whatprovides "$1" 2>/dev/null ;;
        ubuntu)
            ubuntu_pkgset
            [[ $UBUNTU_PKGSET == *" $1 "* ]] ;;
        arch)
            pacman -Qq "$1" &>/dev/null && return 0
            # A group, which pacman -Qq never matches by its own name.
            local members
            members="$(pacman -Sgq "$1" 2>/dev/null)" && [[ -n $members ]] || return 1
            # shellcheck disable=SC2086
            pacman -Qq $members &>/dev/null ;;
    esac
}

# A package's upstream version: no epoch and no Debian revision.
dpkg_version() {
    local v
    v="$(dpkg-query -W -f='${Version}' -- "$1" 2>/dev/null || true)"
    v="${v#*:}"
    printf '%s' "${v%%-*}"
}

# ── what is on offer ──────────────────────────────────────────────────────────
# "(none)" is what apt-cache prints for a name it knows only as a dependency.
apt_candidate_version() {
    local v
    v="$(apt-cache policy -- "$1" 2>/dev/null | awk '/^  Candidate:/ {print $2; exit}')"
    [[ $v == "(none)" ]] && v=""
    v="${v#*:}"
    printf '%s' "${v%%-*}"
}
apt_candidate_exists() { [[ -n "$(apt_candidate_version "$1")" ]]; }

# Of the names given, those an enabled repository has.
offered_packages() {
    local p
    case "$DISTRO" in
        fedora) dnf repoquery --quiet --available --qf '%{name}\n' "$@" 2>/dev/null ;;
        ubuntu) for p in "$@"; do apt_candidate_exists "$p" && echo "$p"; done ;;
    esac
    return 0
}

# Moves from MISSING_PKGS to UNAVAILABLE_PKGS what no enabled repository has.
drop_unavailable() {
    local p offered still=()
    UNAVAILABLE_PKGS=()
    [[ ${#MISSING_PKGS[@]} -gt 0 ]] || return 0
    offered="$(offered_packages "${MISSING_PKGS[@]}")"
    # dnf answers with nothing at all when it is offline.
    [[ -n $offered || $DISTRO == ubuntu ]] || return 0
    for p in "${MISSING_PKGS[@]}"; do
        if grep -qxF -- "$p" <<<"$offered"; then still+=("$p"); else UNAVAILABLE_PKGS+=("$p"); fi
    done
    MISSING_PKGS=("${still[@]}")
}

# After installing: says which of MISSING_PKGS are still not there.
report_installed() {
    local p skipped=()
    [[ $DRY_RUN -eq 0 ]] || return 0
    UBUNTU_PKGSET=""
    for p in "${MISSING_PKGS[@]}"; do
        pkg_installed "$p" || skipped+=("$p")
    done
    if [[ ${#skipped[@]} -eq 0 ]]; then
        ok "packages installed"
    else
        warn "not available here, skipped: ${skipped[*]}"
    fi
}

# ── Hyprland, on Fedora and Ubuntu ────────────────────────────────────────────
hyprland_installed_version() {
    case "$DISTRO" in
        fedora) rpm -q --qf '%{version}' hyprland 2>/dev/null || true ;;
        ubuntu) dpkg_version hyprland ;;
    esac
}

hyprland_candidate_version() {
    case "$DISTRO" in
        fedora) dnf repoquery --quiet --available --qf '%{version}\n' hyprland 2>/dev/null \
                    | sort -V | tail -1 ;;
        ubuntu) apt_candidate_version hyprland ;;
    esac
}

hyprland_too_old() {
    local v
    pkg_installed hyprland || return 1
    v="$(hyprland_installed_version)"
    [[ -n $v ]] && ! version_at_least "$v" "$HYPRLAND_MIN"
}

# Whether this machine can have a usable Hyprland without adding a repository.
hyprland_obtainable() {
    local v
    if pkg_installed hyprland && ! hyprland_too_old; then
        return 0
    fi
    v="$(hyprland_candidate_version)"
    [[ -n $v ]] && version_at_least "$v" "$HYPRLAND_MIN"
}

# For a Hyprland that hyprland_obtainable found.
report_hyprland_source() {
    if pkg_installed hyprland && ! hyprland_too_old; then
        ok "hyprland $(hyprland_installed_version) already installed — keeping it"
    else
        ok "hyprland $(hyprland_candidate_version) is available from an enabled repository"
    fi
}

# An older build starts with none of the configuration applied.
refuse_old_hyprland() {
    if [[ $DRY_RUN -eq 0 ]] && hyprland_too_old; then
        die "hyprland $(hyprland_installed_version) is still installed, and lucent's Lua config needs $HYPRLAND_MIN or newer. See: $1"
    fi
}

# ── Quickshell ────────────────────────────────────────────────────────────────
quickshell_obtainable() {
    pkg_installed quickshell && return 0
    case "$DISTRO" in
        arch)   return 0 ;;
        fedora) [[ "$(offered_packages quickshell)" == quickshell ]] ;;
        ubuntu) apt_candidate_exists quickshell ;;
    esac
}

# The bar and the dock need it, so stop rather than deploy a desktop without them.
check_quickshell() {
    local v
    [[ $DRY_RUN -eq 0 ]] || return 0
    command -v qs >/dev/null \
        || die "Quickshell is not installed, and lucent's bar and dock need it. Run this again without --configs-only to install it."
    v="$(qs --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1 || true)"
    if [[ -n $v ]] && ! version_at_least "$v" "$QUICKSHELL_MIN"; then
        die "Quickshell $v is installed, and lucent's bar and dock need $QUICKSHELL_MIN or newer."
    fi
}

# ── Nerd Fonts, on Fedora and Ubuntu ──────────────────────────────────────────
# Neither packages the fonts the configs name.
NERD_FONTS=( JetBrainsMono NerdFontsSymbolsOnly )
NERD_FONTS_DIR=/usr/local/share/fonts/nerd-fonts
NERD_FONTS_URL=https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1
# From that release's SHA-256.txt. Change these with the version.
NERD_FONTS_SHA256=(
    "04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf  JetBrainsMono.tar.xz"
    "01172f37db8543edb102e5cb5c64101c9f4686630804d49b419aa07b23a69996  NerdFontsSymbolsOnly.tar.xz"
)

nerd_fonts_present() {
    [[ -n "$(fc-list 'JetBrainsMono Nerd Font' family 2>/dev/null)" \
       && -n "$(fc-list 'Symbols Nerd Font' family 2>/dev/null)" ]]
}

install_nerd_fonts() {
    local tmp font pattern
    [[ $DISTRO != arch ]] || return 0
    step "Nerd Fonts"
    if [[ $NERD_FONTS_READY -eq 1 ]]; then
        ok "JetBrainsMono and Symbols Nerd Fonts already installed"
        return 0
    elif [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would install ${NERD_FONTS[*]} into $NERD_FONTS_DIR"
        return 0
    fi
    require_network "fetching the Nerd Fonts"
    tmp="$(mktemp -d)"
    for font in "${NERD_FONTS[@]}"; do
        curl -fsSL --retry 3 -o "$tmp/$font.tar.xz" "$NERD_FONTS_URL/$font.tar.xz"
    done
    ( cd "$tmp" && printf '%s\n' "${NERD_FONTS_SHA256[@]}" | sha256sum -c --quiet ) \
        || die "a Nerd Fonts archive does not match its checksum, so none were installed"
    for font in "${NERD_FONTS[@]}"; do
        mkdir "$tmp/$font"
        tar -xJf "$tmp/$font.tar.xz" -C "$tmp/$font"
        # The Mono and Propo variants triple the size, and no config names them.
        pattern='*.ttf'
        [[ $font == JetBrainsMono ]] && pattern='JetBrainsMonoNerdFont-*.ttf'
        run $SUDO install -d "$NERD_FONTS_DIR/$font"
        find "$tmp/$font" -maxdepth 1 -name "$pattern" -print0 \
            | xargs -0 -r $SUDO install -m644 -t "$NERD_FONTS_DIR/$font/"
    done
    rm -rf "$tmp"
    run $SUDO fc-cache -f "$NERD_FONTS_DIR" >/dev/null
    if nerd_fonts_present; then
        ok "installed into $NERD_FONTS_DIR"
    else
        warn "downloaded, but fontconfig does not see them yet"
    fi
}
