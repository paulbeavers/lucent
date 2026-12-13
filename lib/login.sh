# shellcheck shell=bash
# The login manager: SDDM on Arch, greetd with tuigreet on Fedora and Ubuntu.

# Installs SDDM's theme and the Hyprland config its greeter runs under. The greeter
# cannot read a home directory, so the desktop's generated modules are copied into
# it: the login screen gets the same scale, keyboard layout and VM fixes. The
# config phase calls this again, once those modules exist.
write_greeter() {
    local theme_src="$SCRIPT_DIR/sddm/lucent" theme_dst=/usr/share/sddm/themes/lucent
    local hypr="$CONFIG_DST/hypr" stage m

    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would install the SDDM theme and /etc/lucent/greeter.lua"
        return 0
    fi

    stage="$(mktemp -d)"
    cp "$theme_src"/* "$stage/"
    cp "$SCRIPT_DIR/wallpapers/$DEFAULT_WALLPAPER-3840x2160.png" "$stage/background.png"
    if diff -rq "$stage" "$theme_dst" >/dev/null 2>&1; then
        ok "SDDM theme already current"
    else
        run $SUDO rm -rf "$theme_dst"
        run $SUDO install -d -m 755 "$theme_dst"
        run $SUDO install -m 644 "$stage"/* "$theme_dst/"
        ok "installed the SDDM theme"
    fi
    rm -rf "$stage"

    put_file /etc/lucent/greeter.lua < <(
        cat <<'EOF'
-- Managed by lucent/install.sh: the Hyprland that draws SDDM's greeter.
-- Rebuilt on every run from the desktop's generated modules below;
-- edit those, not this.

hl.config({
    general = { gaps_in = 0, gaps_out = 0, border_size = 0 },
    decoration = { rounding = 0 },
    animations = { enabled = false },
    misc = {
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        background_color         = "rgb(070c12)",
    },
    -- Both popups would land on the login screen, over the password field.
    ecosystem = { no_update_news = true, no_donation_nag = true },
})
-- The desktop's pointer, as env.lua sets it, not Hyprland's fallback.
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Adwaita")
hl.env("HYPRCURSOR_SIZE", "24")
EOF
        for m in monitors gpu keyboard; do
            [[ -r $hypr/$m.lua ]] || continue
            printf '\n-- ── from ~/.config/hypr/%s.lua ──────────────────────────────────────\n' "$m"
            cat "$hypr/$m.lua"
        done
    )
    if [[ $CHANGED -eq 1 ]]; then ok "wrote /etc/lucent/greeter.lua"; else ok "greeter.lua already current"; fi
}

enable_login_manager() {
    if unit_enabled "$DM_UNIT"; then
        ok "$DM_UNIT already enabled"
    else
        run $SUDO systemctl enable "$DM_UNIT"
        did "enabled $DM_UNIT"
    fi
}

# Only under --login-manager: display-manager.service is one alias, which the other
# one holds.
disable_other_dm() {
    [[ -n $OTHER_DM ]] || return 0
    run $SUDO systemctl disable "$OTHER_DM"
    did "disabled $OTHER_DM"
}

setup_sddm() {
    local old greeter_env=""
    step "Configuring SDDM"
    write_greeter

    # The greeter is a Qt Quick client, which dies on its first frame on VMware's
    # graphics. SDDM starts it, not Hyprland, so gpu.lua's variable never gets there.
    [[ $VIRT == vmware ]] && greeter_env="GreeterEnvironment=QT_QUICK_BACKEND=software"
    put_file "$SDDM_CONF" <<EOF
# Managed by lucent/install.sh
#
# The greeter is drawn by Hyprland, under /etc/lucent/greeter.lua, with the
# theme in /usr/share/sddm/themes/lucent.
[General]
DisplayServer=wayland
$greeter_env

[Wayland]
CompositorCommand=start-hyprland -- --config /etc/lucent/greeter.lua

[Theme]
Current=lucent
CursorTheme=Adwaita
EOF
    did "$SDDM_CONF is in place"

    disable_other_dm
    # SDDM is enabled before greetd is removed, so that a removal pacman refuses
    # still leaves a login screen.
    if [[ $REPLACE_GREETD -eq 1 ]]; then run $SUDO systemctl disable greetd.service; fi
    enable_login_manager
    if [[ $REPLACE_GREETD -eq 1 ]]; then
        # Together: greetd and greetd-agreety depend on each other.
        mapfile -t old < <(pacman -Qq | grep -E '^greetd(-|$)')
        if [[ ${#old[@]} -gt 0 ]]; then run $SUDO pacman -Rn --noconfirm "${old[@]}"; fi
        run $SUDO rm -rf /var/cache/tuigreet
        did "replaced greetd + tuigreet"
    fi
}

setup_greetd() {
    local session_cmd=Hyprland user=greetd
    step "Configuring greetd + tuigreet"
    # uwsm gives a proper systemd user session, which portals and user units need.
    if [[ -f /usr/share/wayland-sessions/hyprland-uwsm.desktop ]]; then
        session_cmd='uwsm start hyprland-uwsm.desktop'
        info "using the uwsm-managed Hyprland session"
    else
        info "uwsm session file not found; launching Hyprland directly"
    fi
    # The package's account. Naming one that does not exist means no login screen.
    [[ $DISTRO == ubuntu ]] && user=_greetd

    if [[ $DRY_RUN -eq 0 && -f $GREETD_CONF ]] && ! grep -qE "$OUR_MARK" "$GREETD_CONF"; then
        run $SUDO cp -p "$GREETD_CONF" "$GREETD_CONF.before-lucent"
        ok "kept the previous config as $GREETD_CONF.before-lucent"
    fi
    put_file "$GREETD_CONF" <<EOF
# Managed by lucent/install.sh
[terminal]
vt = 1

[default_session]
command = "tuigreet --remember --remember-user-session --asterisks --time --greeting '$DISTRO_NAME' --cmd '$session_cmd'"
user = "$user"
EOF
    if [[ $DRY_RUN -eq 0 ]]; then
        $SUDO install -d -o "$user" -g "$user" -m 755 /var/cache/tuigreet 2>/dev/null || true
    fi
    did "$GREETD_CONF is in place"

    disable_other_dm
    # A display manager installed later reads this file, as well as the systemd
    # alias, to decide whether to take over.
    if [[ $DISTRO == ubuntu && -d /etc/X11 ]]; then
        put_file /etc/X11/default-display-manager <<<"/usr/sbin/greetd"
        did "/etc/X11/default-display-manager names greetd"
    fi
    enable_login_manager
}

setup_login_manager() {
    [[ $DO_DM -eq 1 ]] || return 0
    if [[ $DISTRO == arch ]]; then setup_sddm; else setup_greetd; fi

    # Fedora Server and minimal installs boot to the text target, which starts no
    # login manager.
    if [[ "$(systemctl get-default 2>/dev/null || true)" == multi-user.target ]]; then
        run $SUDO systemctl set-default graphical.target 2>/dev/null
        did "this machine now boots to the login screen"
    fi
}
