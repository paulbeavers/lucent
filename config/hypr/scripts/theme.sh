#!/usr/bin/env bash
# Colour theme picker — SUPER + SHIFT + T.
#
#     theme.sh                  open the picker
#     theme.sh --set <slug>     apply a theme by filename, e.g. nord
#     theme.sh --list           slug and display name, one per line
#     theme.sh --current        slug of the theme in effect
#     theme.sh --no-reload      skip signalling the running apps (install time)
#     theme.sh --firefox        the current theme into Firefox's profiles only
#
# A theme is ~/.config/hypr/themes/<slug>.theme, `key = value` lines: the colour
# roles in ROLES, a name and a mode (dark or light), and optionally
#
#   font            lucent's pieces and GTK apps
#   mono            the terminal and GTK's monospace
#   icons           GTK's icon theme
#   border          windows without focus, otherwise surface0
#   terminal        the theme foot takes its palette from, otherwise this one
#   terminal_alpha  foot's opacity, 0 to 1
#   terminal_text   foot's text colour, otherwise text
#
# Each app gets a file it includes, apart from wofi and hyprlock, which are
# patched in place: see patch_wofi_css and patch_hyprlock.
set -euo pipefail

CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
THEME_DIR="${THEME_DIR:-$CFG/hypr/themes}"
ACTIVE_FILE="$CFG/hypr/.active-theme"
GTK3_RULES="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/theme-gtk3.css"
RELOAD=1

ROLES=(crust mantle base surface0 surface1 overlay subtext text
       rosewater red peach yellow green teal sapphire blue
       lavender mauve pink)

# Around the generated block in wofi/style.css, and used as regexes.
WOFI_MARK_BEGIN="theme colours begin"
WOFI_MARK_END="theme colours end"

DEFAULT_FONT="JetBrainsMono Nerd Font"
DEFAULT_GTK_FONT="Noto Sans"

declare -A C=()   # the theme
declare -A T=()   # the one the terminal's palette comes from, usually the same

note() { command -v notify-send >/dev/null && notify-send -a Theme "$@" || true; }

die() {
    printf 'theme.sh: %s\n' "$1" >&2
    note "Theme" "$1"
    exit 1
}

# ── reading a theme ───────────────────────────────────────────────────────────

# load_theme FILE ARRAY
load_theme() {
    local file="$1" line key val
    local -n theme="$2"
    [[ -f $file ]] || die "no such theme: $file"
    theme=()
    while IFS= read -r line || [[ -n $line ]]; do
        line="${line%%#*}"
        [[ $line == *=* ]] || continue
        key="${line%%=*}"; val="${line#*=}"
        key="${key//[[:space:]]/}"
        val="${val#"${val%%[![:space:]]*}"}"
        val="${val%"${val##*[![:space:]]}"}"
        [[ -n $key && -n $val ]] || continue
        check_value "$key" "$val" \
            || die "${file##*/}: $key = $val is not $(expected "$key")"
        theme["$key"]="$val"
    done < "$file"
    for key in "${ROLES[@]}"; do
        [[ -n ${theme[$key]:-} ]] || die "${file##*/} has no $key colour (six hex digits, without a #)"
    done
    : "${theme[name]:=unknown}" "${theme[mode]:=dark}" "${theme[font]:=}" "${theme[mono]:=}"
}

# Values are written into Lua, which Hyprland runs, and into CSS, so a theme
# from somewhere else must not be able to end a string or a comment.
check_value() {
    local key="$1" val="$2"
    case "$key" in
        name)            [[ $val != *"*/"* && $val != *[[:cntrl:]]* ]] ;;
        mode)            [[ $val == dark || $val == light ]] ;;
        font|mono|icons) [[ $val != *[\"\'\\\;:,{}\$]* && $val != *[[:cntrl:]]* ]] ;;
        terminal)        [[ $val =~ ^[A-Za-z0-9._-]+$ ]] ;;
        terminal_alpha)  [[ $val =~ ^(0(\.[0-9]+)?|1(\.0+)?)$ ]] ;;
        *)               [[ $val =~ ^[0-9a-fA-F]{6}$ ]] || ! is_colour "$key" ;;
    esac
}

is_colour() { [[ " ${ROLES[*]} border terminal_text " == *" $1 "* ]]; }

expected() {
    case "$1" in
        name)            echo "a plain name" ;;
        mode)            echo "dark or light" ;;
        font|mono|icons) echo "a plain name, without quotes or punctuation" ;;
        terminal)        echo "the filename of a theme, without .theme" ;;
        terminal_alpha)  echo "a number from 0 to 1" ;;
        *)               echo "a colour as six hex digits" ;;
    esac
}

# Both at once and before anything is written, so a bad one changes nothing.
load_themes() {
    local slug="$1" key other
    load_theme "$THEME_DIR/$slug.theme" C
    other="${C[terminal]:-}"
    if [[ -n $other && -f $THEME_DIR/$other.theme ]]; then
        load_theme "$THEME_DIR/$other.theme" T
        T[name]="${C[name]} (terminal: ${T[name]})"
        return
    fi
    if [[ -n $other ]]; then
        printf 'theme.sh: terminal theme %s not found; using %s\n' "$other" "${C[name]}" >&2
    fi
    T=()
    for key in "${!C[@]}"; do T["$key"]="${C[$key]}"; done
}

# ── writing ───────────────────────────────────────────────────────────────────

# stdin to a file, through a rename, so nothing reads half of it.
emit() {
    local dest="$1" tmp
    mkdir -p "${dest%/*}"
    tmp="$(mktemp "${dest}.XXXXXX")"
    cat > "$tmp"
    chmod 644 "$tmp"
    mv "$tmp" "$dest"
}

# replace FILE COMMAND...: the command's output in place of FILE, unless it fails.
replace() {
    local file="$1" tmp
    shift
    tmp="$(mktemp "$file.XXXXXX")"
    if "$@" > "$tmp"; then
        chmod 644 "$tmp"
        mv "$tmp" "$file"
    else
        rm -f "$tmp"
    fi
}

# css_header [LINE]
css_header() {
    echo "/* Generated by theme.sh — edits here are overwritten."
    if [[ -n ${1:-} ]]; then
        echo "   Active theme: ${C[name]}"
        echo "   $1 */"
    else
        echo "   Active theme: ${C[name]} */"
    fi
}

# For theme.lua, which wraps each colour in rgb() itself. env.lua reads mode.
render_hypr() {
    local role
    {
        echo "-- Generated by theme.sh — edits here are overwritten."
        echo "-- Active theme: ${C[name]}"
        echo "return {"
        for role in "${ROLES[@]}"; do
            printf '    %-9s = "%s",\n' "$role" "${C[$role]}"
        done
        printf '    %-9s = "%s",\n' \
            mode "${C[mode]}" \
            font "${C[font]:-$DEFAULT_FONT}" \
            border "${C[border]:-${C[surface0]}}"
        echo "}"
    } | emit "$CFG/hypr/colors.lua"
}

define_colors() {
    local role
    for role in "${ROLES[@]}"; do
        printf '@define-color %-9s #%s;\n' "$role" "${C[$role]}"
    done
}

# The palette and the font, for lucent-shell and lucent-config. Two files,
# because lucent-config's own stylesheet goes between them. The symbol fonts
# stay behind the theme's, for the bar's icons.
render_lucent_css() {
    { css_header; define_colors; } | emit "$CFG/lucent/colors.css"
    {
        css_header
        echo "* {"
        printf '  font-family: "%s", "Symbols Nerd Font", "Font Awesome 6 Free", sans-serif;\n' \
            "${C[font]:-$DEFAULT_FONT}"
        echo "}"
    } | emit "$CFG/lucent/font.css"
}

# ── GTK ───────────────────────────────────────────────────────────────────────

# gsettings is what portal-aware apps and GTK 3 read, and it reaches running
# ones. In a chroot it fails, and the dconf defaults install.sh writes apply.
set_gtk_mode() {
    command -v gsettings >/dev/null || return 0
    local k=org.gnome.desktop.interface
    if [[ ${C[mode]} == light ]]; then
        # prefer-light is GNOME 47's; older schemas only know default.
        gsettings set $k color-scheme prefer-light 2>/dev/null ||
            gsettings set $k color-scheme default 2>/dev/null || true
        gsettings set $k gtk-theme  Adwaita       2>/dev/null || true
        gsettings set $k icon-theme "${C[icons]:-Papirus-Light}" 2>/dev/null || true
    else
        gsettings set $k color-scheme prefer-dark  2>/dev/null || true
        gsettings set $k gtk-theme  Adwaita-dark  2>/dev/null || true
        gsettings set $k icon-theme "${C[icons]:-Papirus-Dark}" 2>/dev/null || true
    fi
    set_gtk_font font-name "${C[font]:-$DEFAULT_GTK_FONT}"
    if [[ -n ${C[mono]} ]]; then
        set_gtk_font monospace-font-name "${C[mono]}"
    else
        gsettings reset $k monospace-font-name 2>/dev/null || true
    fi
}

# The family only: the size is lucent-config's to set.
set_gtk_font() {
    local k=org.gnome.desktop.interface key="$1" family="$2" size
    size="$(gsettings get $k "$key" 2>/dev/null)" || return 0
    size="${size//\'/}"; size="${size##* }"
    [[ $size =~ ^[0-9]+([.][0-9]+)?$ ]] || size=11
    gsettings set $k "$key" "$family $size" 2>/dev/null || true
}

# GTK 3's Adwaita has literal colours in its widget rules, so it needs rules of
# our own, which are in theme-gtk3.css. libadwaita reads CSS variables. Plain
# GTK 4 apps stay stock: no selector tells them from libadwaita's and
# lucent-config's own widgets.
#
# GTK rereads these when the GTK theme's name changes, so a switch between dark
# and light recolours open windows and one between two dark themes does not.
render_gtk_user_css() {
    local from="Imported by gtk.css; see theme.sh's render_gtk_user_css."
    { css_header "$from"; gtk_named_colors; cat "$GTK3_RULES"; } | emit "$CFG/gtk-3.0/lucent.css"
    ensure_css_import "$CFG/gtk-3.0/gtk.css"
    { css_header "$from"; gtk_named_colors; libadwaita_css; } | emit "$CFG/gtk-4.0/lucent.css"
    ensure_css_import "$CFG/gtk-4.0/gtk.css"
}

# lucent_* for our rules, prefixed because named colours are global and an app's
# own @text must not change, and GTK's theme_*, which some apps' CSS uses.
gtk_named_colors() {
    local role
    for role in crust mantle base surface0 surface1 overlay subtext text red mauve; do
        printf '@define-color lucent_%-8s #%s;\n' "$role" "${C[$role]}"
    done
    printf '@define-color %-24s #%s;\n' \
        theme_bg_color "${C[base]}" theme_fg_color "${C[text]}" \
        theme_base_color "${C[base]}" theme_text_color "${C[text]}" \
        theme_selected_bg_color "${C[mauve]}" theme_selected_fg_color "${C[crust]}" \
        theme_unfocused_bg_color "${C[base]}" theme_unfocused_fg_color "${C[text]}" \
        theme_unfocused_base_color "${C[base]}" theme_unfocused_text_color "${C[text]}" \
        theme_unfocused_selected_bg_color "${C[mauve]}" \
        theme_unfocused_selected_fg_color "${C[crust]}" \
        insensitive_fg_color "${C[overlay]}" borders "${C[surface0]}"
}

libadwaita_css() {
    cat <<CSS

/* libadwaita's colours. Plain GTK 4 apps do not read these. */
:root {
  --window-bg-color: #${C[base]};
  --window-fg-color: #${C[text]};
  --view-bg-color: #${C[base]};
  --view-fg-color: #${C[text]};
  --headerbar-bg-color: #${C[mantle]};
  --headerbar-fg-color: #${C[text]};
  --headerbar-border-color: #${C[surface0]};
  --headerbar-backdrop-color: #${C[mantle]};
  --sidebar-bg-color: #${C[mantle]};
  --sidebar-fg-color: #${C[text]};
  --sidebar-backdrop-color: #${C[mantle]};
  --sidebar-border-color: #${C[surface0]};
  --card-bg-color: #${C[mantle]};
  --card-fg-color: #${C[text]};
  --dialog-bg-color: #${C[mantle]};
  --dialog-fg-color: #${C[text]};
  --popover-bg-color: #${C[mantle]};
  --popover-fg-color: #${C[text]};
  --accent-bg-color: #${C[mauve]};
  --accent-fg-color: #${C[crust]};
  --accent-color: #${C[mauve]};
}
CSS
}

# @import has to come before any rule, so it goes at the top of the file and the
# rest of it is kept.
ensure_css_import() {
    local conf="$1" line='@import url("lucent.css");'
    grep -qsF "$line" "$conf" && return 0
    mkdir -p "${conf%/*}"
    replace "$conf" prepend "$line" "$conf"
}

prepend() {
    echo "$1"
    if [[ -f $2 ]]; then cat "$2"; fi
}

# ── Firefox ───────────────────────────────────────────────────────────────────

# Every profile in profiles.ini gets the palette as chrome/lucent.css, an import
# of it in userChrome.css, and the pref without which Firefox ignores that.
# Firefox reads them only at start, so autostart.lua runs --firefox for a
# profile made since the last switch.
render_firefox() {
    local root ini rel path dir
    for root in "$CFG/mozilla/firefox" "$HOME/.mozilla/firefox"; do
        ini="$root/profiles.ini"
        [[ -f $ini ]] || continue
        while IFS=$'\t' read -r rel path; do
            [[ -n $path ]] || continue
            if [[ $rel == 1 ]]; then dir="$root/$path"; else dir="$path"; fi
            [[ -d $dir ]] || continue
            firefox_css | emit "$dir/chrome/lucent.css"
            ensure_css_import "$dir/chrome/userChrome.css"
            ensure_line "$dir/user.js" \
                'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);'
        done < <(awk -F= '
            /^\[/ { if (p != "") print r "\t" p; p = ""; r = "" }
            /^Path=/ { p = substr($0, 6) }
            /^IsRelative=/ { r = $2 }
            END { if (p != "") print r "\t" p }' "$ini")
    done
}

# Firefox's own colour variables, which do not follow GTK. It renames them
# between versions and ignores names it does not know, hence the two sets.
firefox_css() {
    local base="#${C[base]}" mantle="#${C[mantle]}" crust="#${C[crust]}" \
          s0="#${C[surface0]}" s1="#${C[surface1]}" text="#${C[text]}" \
          sub="#${C[subtext]}" accent="#${C[mauve]}"
    cat <<CSS
/* Generated by theme.sh — edits here are overwritten.
   Active theme: ${C[name]}
   Imported by userChrome.css; see theme.sh's render_firefox. */
:root {
  --toolbox-background-color: ${mantle} !important;
  --toolbox-text-color: ${text} !important;
  --toolbox-background-color-inactive: ${mantle} !important;
  --toolbox-text-color-inactive: ${sub} !important;
  --toolbar-background-color: ${base} !important;
  --toolbar-text-color: ${text} !important;
  --tab-background-color: transparent !important;
  --tab-background-color-hover: ${s0} !important;
  --tab-background-color-selected: ${base} !important;
  --tab-text-color: ${sub} !important;
  --tab-text-color-hover: ${text} !important;
  --tab-text-color-selected: ${text} !important;
  --tab-line-selected-color: ${accent} !important;
  --tabpanel-background-color: ${base} !important;
  --toolbar-field-background-color: ${crust} !important;
  --toolbar-field-text-color: ${text} !important;
  --toolbar-field-border-color: ${s0} !important;
  --toolbar-field-background-color-focus: ${crust} !important;
  --toolbar-field-text-color-focus: ${text} !important;
  --toolbar-field-border-color-focus: ${accent} !important;
  --toolbarbutton-background-color-hover: ${s0} !important;
  --toolbarbutton-background-color-active: ${s1} !important;
  --urlbarview-background-color-hover: ${s0} !important;
  --urlbarview-background-color-selected: ${accent} !important;
  --urlbarview-text-color-selected: ${crust} !important;
  --urlbarview-separator-color: ${s0} !important;
  --panel-background-color: ${mantle} !important;
  --panel-text-color: ${text} !important;
  --panel-border-color: ${s0} !important;
  --sidebar-background-color: ${mantle} !important;
  --sidebar-text-color: ${text} !important;
  --chrome-content-separator-color: ${s0} !important;
  --focus-outline-color: ${accent} !important;
  /* The same colours under the names older Firefox reads: Fedora 44 has 150.
     Each version ignores the other's. */
  --toolbox-bgcolor: ${mantle} !important;
  --toolbox-textcolor: ${text} !important;
  --toolbox-bgcolor-inactive: ${mantle} !important;
  --toolbox-textcolor-inactive: ${sub} !important;
  --toolbar-bgcolor: ${base} !important;
  --toolbar-color: ${text} !important;
  --tab-selected-bgcolor: ${base} !important;
  --tab-selected-textcolor: ${text} !important;
  --tab-hover-background-color: ${s0} !important;
  --toolbar-field-color: ${text} !important;
  --toolbar-field-focus-background-color: ${crust} !important;
  --toolbar-field-focus-color: ${text} !important;
  --toolbar-field-focus-border-color: ${accent} !important;
  --toolbarbutton-hover-background: ${s0} !important;
  --toolbarbutton-active-background: ${s1} !important;
  --arrowpanel-background: ${mantle} !important;
  --arrowpanel-color: ${text} !important;
  --arrowpanel-border-color: ${s0} !important;
  --urlbarView-highlight-background: ${accent} !important;
  --urlbarView-highlight-color: ${crust} !important;
  --urlbarView-hover-background: ${s0} !important;
  --urlbarView-separator-color: ${s0} !important;
}
CSS
}

# A line in a file, appended if it is not there.
ensure_line() {
    local file="$1" line="$2"
    [[ -f $file ]] && grep -qxF "$line" "$file" && return 0
    mkdir -p "${file%/*}"
    printf '%s\n' "$line" >> "$file"
}

firefox_only() {
    local slug
    slug="$(cat "$ACTIVE_FILE" 2>/dev/null)" || return 0
    [[ -f "$THEME_DIR/$slug.theme" ]] || return 0
    load_theme "$THEME_DIR/$slug.theme" C
    render_firefox
}

# ── wofi, foot, mako, hyprlock ────────────────────────────────────────────────

# wofi hands GTK its stylesheet as a string, so an @import would be looked up in
# whatever directory it was started from. The colours go between markers instead.
patch_wofi_css() {
    local conf="$CFG/wofi/style.css"
    [[ -w $conf ]] || return 0
    if ! grep -q "$WOFI_MARK_BEGIN" "$conf" || ! grep -q "$WOFI_MARK_END" "$conf"; then
        printf 'theme.sh: %s has no theme markers; wofi keeps its current colours\n' \
            "$conf" >&2
        return 0
    fi
    replace "$conf" wofi_css "$conf"
}

wofi_css() {
    sed "/$WOFI_MARK_BEGIN/q" "$1"
    define_colors
    printf '* { font-family: "%s", sans-serif; }\n' "${C[font]:-$DEFAULT_FONT}"
    sed -n "/$WOFI_MARK_END/,\$p" "$1"
}

# foot 1.26 renamed [colors] to [colors-dark] and [colors-light], and 1.28
# removed the old name. Ubuntu 26.04 has 1.25.
foot_has_color_themes() {
    local v
    v="$(foot --version 2>/dev/null | sed -n 's/^foot version: \([0-9]*\.[0-9]*\).*/\1/p')"
    [[ -z $v ]] && return 0
    (( ${v%%.*} > 1 || ${v#*.} >= 26 ))
}

# The palette is T's; the font and the opacity are the desktop theme's.
render_foot() {
    local mode="${T[mode]}" n role=(_ red green yellow blue pink teal)
    {
        echo "# Generated by theme.sh — edits here are overwritten."
        echo "# Active theme: ${T[name]}"
        echo
        if foot_has_color_themes || [[ -n ${C[mono]} ]]; then
            echo "[main]"
        fi
        # In place of foot.ini's, which comes before its include of this file.
        [[ -n ${C[mono]} ]] &&
            echo "font=${C[mono]}:size=11.5, Symbols Nerd Font Mono:size=11.5"
        if foot_has_color_themes; then
            echo "initial-color-theme=$mode"
            echo
            echo "[colors-$mode]"
        else
            echo
            echo "[colors]"
        fi
        # Translucent over a dark wallpaper, a light palette only turns grey.
        if [[ -n ${C[terminal_alpha]:-} ]]; then
            echo "alpha=${C[terminal_alpha]}"
        elif [[ $mode == light ]]; then
            echo "alpha=1.0"
        else
            echo "alpha=0.95"
        fi
        echo "foreground=${T[terminal_text]:-${T[text]}}"
        echo "background=${T[base]}"
        echo "selection-foreground=${T[base]}"
        echo "selection-background=${T[rosewater]}"
        echo "cursor=${T[base]} ${T[rosewater]}"
        echo "urls=${T[rosewater]}"
        echo
        # Programs print ANSI black as text and white as a fill, so on a light
        # palette black has to be dark and white light.
        if [[ $mode == light ]]; then
            echo "regular0=${T[subtext]}"
            echo "bright0=${T[overlay]}"
            echo "regular7=${T[surface1]}"
            echo "bright7=${T[surface0]}"
        else
            echo "regular0=${T[surface1]}"
            echo "bright0=${T[overlay]}"
            echo "regular7=${T[subtext]}"
            echo "bright7=${T[text]}"
        fi
        for n in 1 2 3 4 5 6; do
            echo "regular$n=${T[${role[n]}]}"
            echo "bright$n=${T[${role[n]}]}"
        done
    } | emit "$CFG/foot/colors.ini"
}

# mako has no variables, so every section that sets a colour is here. Its config
# includes this before declaring any section of its own.
render_mako() {
    {
        echo "# Generated by theme.sh — edits here are overwritten."
        echo "# Active theme: ${C[name]}"
        echo
        [[ -n ${C[font]} ]] && echo "font=${C[font]} 11"
        echo "background-color=#${C[base]}e6"
        echo "text-color=#${C[text]}"
        echo "border-color=#${C[mauve]}"
        echo "progress-color=over #${C[surface1]}"
        echo
        echo "[urgency=low]"
        echo "border-color=#${C[surface1]}"
        echo "text-color=#${C[subtext]}"
        echo "default-timeout=4000"
        echo
        echo "[urgency=normal]"
        echo "border-color=#${C[mauve]}"
        echo
        echo "[urgency=critical]"
        echo "border-color=#${C[red]}"
        echo "background-color=#${C[base]}f2"
        echo "text-color=#${C[red]}"
        echo "# Critical notifications stay until dismissed."
        echo "default-timeout=0"
    } | emit "$CFG/mako/colors"
}

# In place rather than an include: a mistake in hyprlock's config locks you out,
# and it has no way to check one.
patch_hyprlock() {
    local conf="$CFG/hypr/hyprlock.conf"
    [[ -w $conf ]] || return 0
    # shellcheck disable=SC2016  # awk's $, not the shell's
    replace "$conf" awk -v c_text="${C[text]}"       -v c_mauve="${C[mauve]}" \
        -v c_red="${C[red]}"         -v c_surface="${C[surface0]}" \
        -v c_subtext="${C[subtext]}" \
        -v font="${C[font]:-$DEFAULT_FONT}" '
        function setvar(n, v) { return sprintf("$%-7s = rgb(%s)", n, v) }
        /^[[:space:]]*\$text[[:space:]]*=/    { print setvar("text",    c_text);    next }
        /^[[:space:]]*\$mauve[[:space:]]*=/   { print setvar("mauve",   c_mauve);   next }
        /^[[:space:]]*\$red[[:space:]]*=/     { print setvar("red",     c_red);     next }
        /^[[:space:]]*\$surface[[:space:]]*=/ { print setvar("surface", c_surface); next }
        # Pango markup inside hyprlang escapes "#" as "##".
        /placeholder_text/ { sub(/##[0-9a-fA-F]{6}/, "##" c_subtext); print; next }
        /fail_text/        { sub(/##[0-9a-fA-F]{6}/, "##" c_red);     print; next }
        # A weight after the family is kept: "<font> ExtraBold".
        /^[[:space:]]*font_family[[:space:]]*=/ {
            match($0, /^[[:space:]]*font_family[[:space:]]*=[[:space:]]*/)
            w = ""
            if ($0 ~ / ExtraBold[[:space:]]*$/) w = " ExtraBold"
            print substr($0, 1, RLENGTH) font w; next
        }
        { print }
    ' "$conf"
}

# ── the running session ───────────────────────────────────────────────────────

# foot reads colors.ini only at start, but takes new colours from escape
# sequences in its output, so they are written to each window's pty: OSC 4 for
# the palette, 10 and 11 for text and background ([percent] is the opacity), 12
# for the cursor, 17 and 19 for the selection.
recolor_foot() {
    local ini="$CFG/foot/colors.ini" seq pid child pts
    [[ -r $ini ]] || return 0
    seq="$(awk -F= '
        /^\[/ || /^#/ || NF < 2 { next }
        { k = $1; v = $2; gsub(/[ \t]/, "", k); sub(/^[ \t]+/, "", v) }
        k ~ /^regular[0-7]$/ { printf "\033]4;%d;#%s\033\\", substr(k, 8), v }
        k ~ /^bright[0-7]$/  { printf "\033]4;%d;#%s\033\\", substr(k, 7) + 8, v }
        k == "foreground"    { printf "\033]10;#%s\033\\", v }
        k == "background"    { bg = v }
        k == "alpha"         { alpha = int(v * 100 + 0.5) }
        k == "cursor"        { split(v, c, " "); if (c[2] != "") printf "\033]12;#%s\033\\", c[2] }
        k == "selection-background" { printf "\033]17;#%s\033\\", v }
        k == "selection-foreground" { printf "\033]19;#%s\033\\", v }
        END {
            if (bg != "") {
                if (alpha != "") printf "\033]11;[%d]#%s\033\\", alpha, bg
                else printf "\033]11;#%s\033\\", bg
            }
        }' "$ini")"
    [[ -n $seq ]] || return 0
    # A window's pty is the one its child, the shell, has open.
    for pid in $(pgrep -u "$UID" -x foot); do
        for child in $(pgrep -P "$pid"); do
            pts="$(readlink "/proc/$child/fd/0" 2>/dev/null)" || continue
            [[ $pts == /dev/pts/* && -w $pts ]] || continue
            timeout 1 bash -c 'printf "%s" "$1" > "$2"' _ "$seq" "$pts" 2>/dev/null || true
        done
    done
}

# The starch lattice wallpaper comes dark and light. If it is in use, the one for
# the theme's mode takes its place; any other wallpaper is left alone.
match_wallpaper() {
    local active="$CFG/hypr/.active-wallpaper" img name dir want
    local script="$CFG/hypr/scripts/wallpaper.sh"
    [[ -r $active && -x $script ]] || return 0
    img="$(<"$active")"
    dir="${img%/*}"; name="${img##*/}"
    [[ $name =~ ^starch-lattice(-light)?-([0-9]+x[0-9]+)\.png$ ]] || return 0
    if [[ ${C[mode]} == light ]]; then
        want="$dir/starch-lattice-light-${BASH_REMATCH[2]}.png"
    else
        want="$dir/starch-lattice-${BASH_REMATCH[2]}.png"
    fi
    [[ $want != "$img" && -f $want ]] || return 0
    if [[ $RELOAD -eq 1 ]]; then
        "$script" --set "$want" >/dev/null 2>&1 || true
    else
        "$script" --no-reload --set "$want" >/dev/null 2>&1 || true
    fi
}

reload_apps() {
    hyprctl reload >/dev/null 2>&1 || true
    "$CFG/hypr/scripts/bar.sh" --theme 2>/dev/null || true
    makoctl reload >/dev/null 2>&1 || true
    recolor_foot
}

apply() {
    local slug="$1"
    load_themes "$slug"
    render_hypr
    render_lucent_css
    patch_wofi_css
    render_foot
    render_mako
    patch_hyprlock
    # Before set_gtk_mode, whose change of theme name is when GTK 3 rereads it.
    render_gtk_user_css
    render_firefox
    set_gtk_mode
    match_wallpaper
    printf '%s\n' "$slug" > "$ACTIVE_FILE"
    if [[ $RELOAD -eq 1 ]]; then
        reload_apps
        note "Theme" "${C[name]}"
    fi
}

# Themes that share a display name have their slug after it, so that the name is
# enough to tell which one was picked.
list_themes() {
    local f i label slugs=() names=()
    local -A seen=()
    [[ -d $THEME_DIR ]] || die "no theme directory: $THEME_DIR"
    for f in "$THEME_DIR"/*.theme; do
        [[ -f $f ]] || continue
        slugs+=("$(basename "$f" .theme)")
        names+=("$(sed -n 's/^[[:space:]]*name[[:space:]]*=[[:space:]]*//p' "$f" | head -1)")
        label="${names[-1]:=${slugs[-1]}}"
        seen["$label"]+=x
    done
    for i in "${!slugs[@]}"; do
        label="${names[i]}"
        [[ ${seen["$label"]} == x ]] || label+=" (${slugs[i]})"
        printf '%s\t%s\n' "${slugs[i]}" "$label"
    done
}

# --no-reload can precede any other argument.
if [[ ${1:-} == --no-reload ]]; then RELOAD=0; shift; fi

case "${1:-}" in
    --list)    list_themes ;;
    --current) cat "$ACTIVE_FILE" 2>/dev/null || echo "unknown" ;;
    --firefox) firefox_only ;;
    --set)
        [[ -n ${2:-} ]] || die "--set needs a theme slug (try --list)"
        apply "$2"
        ;;
    "")
        mapfile -t rows < <(list_themes)
        [[ ${#rows[@]} -gt 0 ]] || die "no themes in $THEME_DIR"
        current="$(cat "$ACTIVE_FILE" 2>/dev/null || true)"
        choice="$(printf '%s\n' "${rows[@]#*$'\t'}" \
            | wofi --dmenu --prompt "Theme${current:+ (${current})}" \
                   --width 420 --height 400 --cache-file /dev/null --insensitive)" || exit 0
        [[ -n $choice ]] || exit 0
        for row in "${rows[@]}"; do
            if [[ ${row#*$'\t'} == "$choice" ]]; then apply "${row%%$'\t'*}"; exit 0; fi
        done
        die "no theme named $choice"
        ;;
    *) die "unknown option: $1 (try --list)" ;;
esac
