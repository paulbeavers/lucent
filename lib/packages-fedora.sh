# shellcheck shell=bash disable=SC2034
# What install.sh installs on Fedora, group for group as packages-arch.sh does. A
# package no enabled repository has is skipped and reported.

PKGS_BASE=(
    git curl wget2-wget man-db man-pages
    xdg-user-dirs xdg-utils
    unzip zip 7zip
    nano
)

# mesa-vulkan-drivers carries every Mesa Vulkan driver, so the card adds little.
PKGS_GPU=(
    mesa-dri-drivers mesa-vulkan-drivers vulkan-loader vulkan-tools
    libva libva-utils glx-utils
    xorg-x11-server-Xwayland
)
PKGS_GPU_AMD=( mesa-va-drivers )
# Both Intel drivers are in RPM Fusion.
PKGS_GPU_INTEL=( intel-media-driver )
PKGS_GPU_INTEL_OLD=( libva-intel-driver )
# NVIDIA's is too, and wants Secure Boot handling this script should not guess at.
PKGS_GPU_NVIDIA=()
PKGS_GPU_VIRTUAL=()
PKGS_GPU_UNKNOWN=()
PKGS_GPU32=()
PKGS_GPU32_AMD=()
PKGS_GPU32_INTEL=()
PKGS_GPU32_NVIDIA=()

# The wl driver is RPM Fusion's akmod-wl, which is left to the user.
PKGS_BROADCOM=()

PKGS_AUDIO=(
    pipewire pipewire-alsa pipewire-pulseaudio pipewire-jack-audio-connection-kit
    wireplumber pavucontrol playerctl
    alsa-utils
)
# PC sound firmware. Apple silicon has its own stack, from the Asahi Remix.
if [[ $ARCH == x86_64 ]]; then PKGS_AUDIO+=( alsa-firmware alsa-sof-firmware ); fi

PKGS_HYPRLAND=(
    hyprland uwsm
    swaybg hyprlock hypridle hyprpicker hyprsunset
    hyprpolkitagent hyprland-guiutils
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    qt5-qtwayland qt6-qtwayland
)
# Fedora has no nwg-look, nwg-displays or starship.
PKGS_DESKTOP=(
    wofi mako libnotify
    foot
    Thunar thunar-volman thunar-archive-plugin tumbler file-roller
    gvfs gvfs-mtp udiskie
    network-manager-applet
    gnome-keyring
    swayosd brightnessctl
    grim slurp swappy wl-clipboard cliphist
    imv mpv
    ImageMagick jq
    python3-gobject
    quickshell
    dconf
)
# The Nerd Fonts are not packaged: see install_nerd_fonts.
PKGS_FONTS=(
    jetbrains-mono-fonts-all
    fontawesome-fonts-all
    google-noto-sans-fonts google-noto-serif-fonts google-noto-sans-mono-fonts
    google-noto-color-emoji-fonts google-noto-sans-cjk-fonts
)
PKGS_THEME=( papirus-icon-theme adwaita-icon-theme gnome-themes-extra gtk3 gtk4 )
PKGS_APPS=( firefox neovim vim-enhanced )
# lazygit is only in the atim/lazygit COPR.
PKGS_SHELL=( fastfetch btop ripgrep fd-find bat eza fzf zoxide bash-completion lazygit )
# Without greetd-selinux, SELinux stops greetd starting a session.
PKGS_LOGIN=( greetd greetd-selinux tuigreet )
PKGS_BLUETOOTH=( bluez blueman )
# steam is in the Asahi COPR on Apple silicon and in RPM Fusion on x86_64.
PKGS_GAMING=( steam gamemode mangohud )
