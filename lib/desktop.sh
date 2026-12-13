# shellcheck shell=bash
# The config phase apart from the generated files: ~/.config, the settings app, the
# theme, the wallpaper and the dark defaults, and the checks at the end.

# A file as it compares. theme.sh and wallpaper.sh patch two of them in place, so
# those values are masked, or every run would back both up and copy them again.
themed_view() {
    case "$1" in
        hypr/hyprlock.conf)
            sed -E -e 's/rgb\([0-9a-fA-F]{6}\)/rgb()/g' -e 's/##[0-9a-fA-F]{6}/##/g' \
                   -e 's/^([[:space:]]*(path|font_family)[[:space:]]*=).*/\1/' "$2" ;;
        wofi/style.css)
            sed '/theme colours begin/,/theme colours end/d' "$2" ;;
        *)
            cat "$2" ;;
    esac
}

# Copies config/ into ~/.config, file by file: identical files are left alone,
# changed ones are backed up first, and nothing only the user has is removed.
sync_configs() {
    local src rel dst f added=0 changed=0 same=0 files=() verb="updated"
    step "Syncing configuration files"
    while IFS= read -r -d '' src; do
        rel="${src#"$SCRIPT_DIR/config"/}"
        dst="$CONFIG_DST/$rel"
        if [[ -f $dst ]] && { cmp -s "$src" "$dst" \
                || cmp -s <(themed_view "$rel" "$src") <(themed_view "$rel" "$dst"); }; then
            same=$((same + 1))
            continue
        fi
        if [[ -e $dst ]]; then
            changed=$((changed + 1))
            files+=("$rel")
        else
            added=$((added + 1))
            files+=("$rel  (new)")
        fi
        [[ $DRY_RUN -eq 0 ]] || continue
        if [[ -e $dst ]]; then back_up "$dst"; fi
        mkdir -p "$(dirname "$dst")"
        cp --preserve=mode "$src" "$dst"
        # Install media strips modes, and keybinds run these directly.
        if [[ $src == *.sh ]]; then chmod 755 "$dst"; fi
    done < <(find "$SCRIPT_DIR/config" -type f -print0)

    if [[ ${#files[@]} -eq 0 ]]; then
        ok "all $same config files already up to date"
        return 0
    fi
    [[ $DRY_RUN -eq 1 ]] && verb="[dry-run] would update"
    for f in "${files[@]}"; do info "$verb  $f"; done
    did "$added added, $changed updated, $same unchanged"
    if [[ $changed -gt 0 ]]; then did "previous versions are in $BACKUP_DIR"; fi
}

# defaults/ is copied only where missing: lucent-config owns those files afterwards,
# and syncing them would undo its settings on every run.
seed_defaults() {
    local src rel
    while IFS= read -r -d '' src; do
        rel="${src#"$SCRIPT_DIR/defaults"/}"
        [[ -e $CONFIG_DST/$rel ]] && continue
        if [[ $DRY_RUN -eq 1 ]]; then
            info "[dry-run] would add $rel"
        else
            mkdir -p "$CONFIG_DST/$(dirname "$rel")"
            cp --preserve=mode "$src" "$CONFIG_DST/$rel"
            ok "added $rel (lucent-config's from now on)"
        fi
    done < <(find "$SCRIPT_DIR/defaults" -type f -print0)
}

# repair <file under ~/.config> <what is wrong> <sed script>: apply the script to a
# file lucent-config owns, with a backup, if it changes anything. REPAIRED says so.
repair() {
    local file="$CONFIG_DST/$1" tmp
    REPAIRED=0
    [[ -f $file ]] || return 0
    tmp="$(mktemp)"
    sed -E "$3" "$file" > "$tmp"
    if ! cmp -s "$tmp" "$file"; then
        REPAIRED=1
        if [[ $DRY_RUN -eq 1 ]]; then
            info "[dry-run] would repair $1: $2"
        else
            back_up "$file"
            cat "$tmp" > "$file"
            ok "repaired $1: $2"
        fi
    fi
    rm -f "$tmp"
}

# Lines that lucent wrote into these files up to 26.12.1, and that the sync and
# seed_defaults leave as they are. Only those exact lines: the rest may be the user's.
repair_owned_configs() {
    local inhibit='\n\1inhibit_sleep = 3'
    # Not a Lua name, so hyprland.lua stopped loading there.
    repair hypr/settings.lua "tap-to-click is not valid Lua" \
        's/^([[:space:]]*)tap-to-click = /\1tap_to_click = /'

    # lock.sh starts hyprlock again when it dies, so it has to run even if one is
    # there. Without that word in lock_cmd, hypridle has to be told to hold the sleep
    # until the session is locked. brightnessctl alone can pick a light that is not
    # the screen's.
    if grep -qsE '^[[:space:]]*inhibit_sleep[[:space:]]*=' "$CONFIG_DST/hypr/hypridle.conf"; then inhibit=""; fi
    repair hypr/hypridle.conf "the lock and dim commands" '
        s/^([[:space:]]*)(lock_cmd[[:space:]]*=[[:space:]]*)pidof hyprlock \|\| (~\/\.config\/hypr\/scripts\/lock\.sh)[[:space:]]*$/\1\2\3'"$inhibit"'/
        s/^([[:space:]]*on-timeout[[:space:]]*=[[:space:]]*brightnessctl )(-s set 10%[[:space:]]*)$/\1-c backlight \2/
        s/^([[:space:]]*on-resume[[:space:]]*=[[:space:]]*brightnessctl )(-r[[:space:]]*)$/\1-c backlight \2/'
    if [[ $REPAIRED -eq 1 ]]; then info "hypridle reads it at the next login"; fi
}

# Moves what an older lucent deployed, and this one does not, into the backup: the
# waybar bar and GTK dock, and the hyprlang config, which hyprland.lua replaces.
retire_old_configs() {
    local rel retired=()
    for rel in waybar lucent-dock hypr/scripts/waybar.sh; do
        if [[ -e $CONFIG_DST/$rel ]]; then retired+=("$rel"); fi
    done
    if [[ -f $CONFIG_DST/hypr/hyprland.conf ]]; then
        for rel in hyprland env theme input keybinds rules autostart monitors gpu colors; do
            if [[ -f $CONFIG_DST/hypr/$rel.conf ]]; then retired+=("hypr/$rel.conf"); fi
        done
    fi
    if [[ ${#retired[@]} -eq 0 ]]; then
        return 0
    elif [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would move retired configs to $BACKUP_DIR: ${retired[*]}"
        return 0
    fi
    for rel in "${retired[@]}"; do
        mkdir -p "$(dirname "$BACKUP_DIR/$rel")"
        mv "$CONFIG_DST/$rel" "$BACKUP_DIR/$rel"
    done
    ok "moved retired configs to $BACKUP_DIR: ${retired[*]}"
}

# One line in ~/.bashrc loads config/bash/bashrc; the rest of the file is the user's.
hook_bashrc() {
    grep -qsF '.config/bash/bashrc' "$HOME/.bashrc" && return 0
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would make ~/.bashrc load ~/.config/bash/bashrc"
        return 0
    fi
    printf '\n[[ -f ~/.config/bash/bashrc ]] && . ~/.config/bash/bashrc\n' >> "$HOME/.bashrc"
    ok "$HOME/.bashrc now loads ~/.config/bash/bashrc"
}

# ── the settings app ──────────────────────────────────────────────────────────
# Copied and not linked, so it keeps working after this checkout is deleted.
install_settings_app() {
    local src="$SCRIPT_DIR/lucent-config" dst=/usr/local/lib/lucent-config stage
    step "Settings app"
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would install lucent-config to $dst"
        return 0
    fi
    # Staged and compared first, so a run with nothing new asks for no root.
    stage="$(mktemp -d)"
    cp -R "$src/lucentconfig" "$src/lucent-config" "$stage/"
    find "$stage" -name __pycache__ -type d -prune -exec rm -rf {} +
    chmod 755 "$stage/lucent-config"
    cp "$SCRIPT_DIR/RELEASE" "$stage/lucentconfig/"
    if diff -rq "$stage" "$dst" >/dev/null 2>&1 \
       && [[ "$(readlink /usr/local/bin/lucent-config 2>/dev/null || true)" == "$dst/lucent-config" ]] \
       && cmp -s "$src/lucent-config.desktop" /usr/share/applications/lucent-config.desktop; then
        ok "lucent-config already current"
    else
        run $SUDO rm -rf "$dst"
        run $SUDO mkdir -p "$dst"
        run $SUDO cp -R "$stage/lucentconfig" "$stage/lucent-config" "$dst/"
        run $SUDO chmod -R u=rwX,go=rX "$dst"
        run $SUDO chmod 755 "$dst/lucent-config"
        run $SUDO ln -sfn "$dst/lucent-config" /usr/local/bin/lucent-config
        run $SUDO install -Dm644 "$src/lucent-config.desktop" \
            /usr/share/applications/lucent-config.desktop
        ok "lucent-config installed — \"Settings\" in the launcher, or the modifier + I"
    fi
    rm -rf "$stage"

    # Its first name. Left in place it is a second "Settings" in the launcher.
    if [[ -e /usr/local/lib/starch-config || -L /usr/local/bin/starch-config \
          || -e /usr/share/applications/starch-config.desktop ]]; then
        run $SUDO rm -rf /usr/local/lib/starch-config /usr/local/bin/starch-config \
            /usr/share/applications/starch-config.desktop
        info "removed the old starch-config"
    fi
}

# ── theme and wallpaper ───────────────────────────────────────────────────────
# theme.sh renders colours into files that do not exist until it has run, so this
# runs on every install. It keeps the user's pick.
apply_theme() {
    local script="$CONFIG_DST/hypr/scripts/theme.sh" dir="$CONFIG_DST/hypr/themes"
    local theme="$DEFAULT_THEME" prev
    step "Colour theme"
    if [[ -r $CONFIG_DST/hypr/.active-theme ]]; then
        prev="$(<"$CONFIG_DST/hypr/.active-theme")"
        if [[ -f $dir/$prev.theme ]]; then theme="$prev"; fi
    fi
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would apply the $theme colour theme"
    elif "$script" --no-reload --set "$theme"; then
        ok "applied the $theme colour theme"
        info "SUPER+SHIFT+T switches between $(find "$dir" -name '*.theme' | wc -l) schemes"
    else
        warn "could not apply the $theme theme — try: theme.sh --list"
    fi
}

# The render of the default wallpaper that fits the largest connected display: the
# wide one past 19:10, which is between 16:9 and an ultrawide, and the 5K one on
# anything else wider than 4K.
default_wallpaper() {
    local conn width height max_w=1920 max_h=1080 size=3840x2160
    for conn in "${CONNECTED[@]}"; do
        read -r width height <<<"$(display_mode "$conn")"
        if (( ${width:-0} > max_w )); then max_w=$width; fi
        if (( ${height:-0} > max_h )); then max_h=$height; fi
    done
    if (( max_w * 10 > max_h * 19 )); then
        size=5120x2160
    elif (( max_w > 3840 )) && [[ -f $SCRIPT_DIR/wallpapers/$DEFAULT_WALLPAPER-5120x2880.png ]]; then
        size=5120x2880
    fi
    echo "$DEFAULT_WALLPAPER-$size.png"
}

install_wallpapers() {
    local dir="$HOME/Pictures/wallpapers" script="$CONFIG_DST/hypr/scripts/wallpaper.sh"
    local active="$CONFIG_DST/hypr/.active-wallpaper" wallpaper
    step "Wallpaper"
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would install the starch wallpapers into $dir"
        info "[dry-run] would restore the recorded wallpaper"
        return 0
    fi
    mkdir -p "$dir"
    # -n, so an image swapped out by hand stays swapped.
    cp -n "$SCRIPT_DIR"/wallpapers/*.png "$dir/"
    ok "installed the starch wallpapers into $dir"

    # The sync above can have put the shipped name back into hyprlock.conf, so the
    # recorded pick is applied again. A first install has none.
    wallpaper="$(default_wallpaper)"
    if [[ -r $active ]] && "$script" --no-reload --restore; then
        ok "restored $(basename "$(<"$active")")"
    elif "$script" --no-reload --set "$dir/$wallpaper"; then
        ok "set the default wallpaper ($wallpaper)"
    else
        warn "no wallpaper could be set"
    fi
    info "SUPER+W picks between these and the wallpapers Hyprland ships in /usr/share/hypr"
}

# ── dark by default ───────────────────────────────────────────────────────────
# What asks the desktop portal for a colour scheme, Firefox above all, reads dconf
# and not settings.ini. A system default needs no session bus, so it works in a
# chroot, and gives way to anything the user sets.
write_dark_defaults() {
    local profile=/etc/dconf/profile/user db=/etc/dconf/db/local.d/00-lucent-theme
    local old=/etc/dconf/db/local.d/00-starch-theme changed=0     # old: its first name
    step "Dark theme defaults"
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would write the system dconf defaults"
        return 0
    elif ! command -v dconf >/dev/null; then
        warn "dconf is not installed; portal-aware apps will not follow the theme"
        return 0
    fi
    # Fedora's profile names more databases than ours, so only a missing one is added.
    if [[ ! -f $profile ]]; then
        put_file "$profile" <<<$'user-db:user\nsystem-db:local'
        changed=1
    elif ! grep -qx 'system-db:local' "$profile"; then
        echo "system-db:local" | run $SUDO tee -a "$profile" >/dev/null
        changed=1
    fi
    put_file "$db" <<'EOF'
# Generated by lucent.
[org/gnome/desktop/interface]
gtk-theme='Adwaita-dark'
icon-theme='Papirus-Dark'
color-scheme='prefer-dark'
font-name='Noto Sans 11'
cursor-theme='Adwaita'
EOF
    [[ $CHANGED -eq 0 ]] || changed=1
    if [[ -e $old ]]; then
        run $SUDO rm -f "$old"
        changed=1
    fi
    if [[ $changed -eq 0 ]]; then
        ok "dark is already the system default"
    elif run $SUDO dconf update; then
        ok "dark is the system default (portal-aware apps included)"
    else
        warn "dconf update failed; Firefox may come up light"
    fi

    # Only the cursor: the rest follows the colour theme, which is theme.sh's.
    if [[ -z $FOR_USER ]] && command -v gsettings >/dev/null; then
        gsettings set org.gnome.desktop.interface cursor-theme 'Adwaita' 2>/dev/null || true
    fi
}

# ── checks ────────────────────────────────────────────────────────────────────
validate_config() {
    local sig result errors
    [[ $DRY_RUN -eq 0 ]] || return 0
    step "Validating configuration"
    # Advisory: it exits non-zero without a seat or a runtime directory too, which
    # is the ordinary case in a chroot.
    if command -v Hyprland >/dev/null; then
        result="$(Hyprland --verify-config -c "$CONFIG_DST/hypr/hyprland.lua" 2>&1 | tail -1 || true)"
        if [[ $result == *"config ok"* ]]; then
            ok "hyprland.lua parses"
        elif [[ -n ${XDG_RUNTIME_DIR:-} && $result != *XDG_RUNTIME_DIR* ]]; then
            warn "hyprland.lua has errors:"
            printf '%s\n' "$result" | sed 's/^/        /'
        fi
    fi

    # Under --for-user a compositor that answers is the installer's, not this
    # account's, and must not be reloaded.
    sig="${HYPRLAND_INSTANCE_SIGNATURE:-$(ls -1t "${XDG_RUNTIME_DIR:-/run/user/$UID}/hypr" 2>/dev/null | head -1 || true)}"
    if [[ -n $FOR_USER || -z $sig ]] || ! command -v hyprctl >/dev/null; then
        info "after logging in, verify with:  hyprctl configerrors"
        return 0
    fi
    # One group under || true: the ERR trap reaches into command substitutions, and
    # a guard on the last command alone does not cover the first.
    errors="$( { HYPRLAND_INSTANCE_SIGNATURE="$sig" hyprctl reload >/dev/null 2>&1; \
                 HYPRLAND_INSTANCE_SIGNATURE="$sig" hyprctl configerrors 2>/dev/null; } || true )"
    if [[ -z $errors ]] || grep -qi 'no errors' <<<"$errors"; then
        ok "Hyprland reloaded with no config errors"
    else
        warn "Hyprland reported config errors:"
        printf '%s\n' "$errors" | sed 's/^/        /'
    fi
}
