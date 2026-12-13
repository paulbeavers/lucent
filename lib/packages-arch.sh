# shellcheck shell=bash disable=SC2034
# What install.sh installs on Arch, grouped so it is obvious what to drop for a
# leaner system. Only array assignments belong here: starch sources this file to
# decide what its install medium carries.

PKGS_BASE=(
    base-devel git curl wget man-db man-pages
    xdg-user-dirs xdg-utils
    unzip zip 7zip
    # reflector is AUR-only, and nothing here may need an AUR helper.
    rate-mirrors pacman-contrib
    nano
)

# Every machine gets PKGS_GPU; the card decides which of the others is added.
PKGS_GPU=(
    mesa vulkan-icd-loader vulkan-mesa-layers vulkan-tools
    libva libva-utils mesa-utils
    xorg-xwayland
)
PKGS_GPU_AMD=( vulkan-radeon )
PKGS_GPU_INTEL=( vulkan-intel intel-media-driver )
# intel-media-driver starts at Broadwell.
PKGS_GPU_INTEL_OLD=( vulkan-intel libva-intel-driver )
# The open kernel modules, which start at Turing. A DKMS module also needs the
# headers of every installed kernel, which install.sh adds.
PKGS_GPU_NVIDIA=( nvidia-open-dkms nvidia-utils nvidia-settings egl-wayland libva-nvidia-driver )
PKGS_GPU_VIRTUAL=( vulkan-virtio vulkan-swrast )
# Software rendering, so the session at least comes up.
PKGS_GPU_UNKNOWN=( vulkan-swrast )

# 32-bit counterparts, only with --gaming.
PKGS_GPU32=( lib32-mesa lib32-vulkan-icd-loader )
PKGS_GPU32_AMD=( lib32-vulkan-radeon )
PKGS_GPU32_INTEL=( lib32-vulkan-intel )
PKGS_GPU32_NVIDIA=( lib32-nvidia-utils )

# The Broadcom cards in broadcom-ids.sh. Needs kernel headers too.
PKGS_BROADCOM=( broadcom-wl-dkms )

PKGS_AUDIO=(
    pipewire pipewire-alsa pipewire-pulse pipewire-jack
    wireplumber pavucontrol playerctl
    alsa-utils alsa-firmware sof-firmware
)
PKGS_HYPRLAND=(
    hyprland uwsm
    swaybg hyprlock hypridle hyprpicker hyprsunset
    hyprpolkitagent hyprland-guiutils
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    qt5-wayland qt6-wayland
)
PKGS_DESKTOP=(
    wofi mako libnotify
    foot
    thunar thunar-volman thunar-archive-plugin tumbler file-roller
    gvfs gvfs-mtp udiskie
    network-manager-applet
    gnome-keyring
    swayosd brightnessctl
    grim slurp swappy wl-clipboard cliphist
    nwg-look nwg-displays
    imv mpv
    imagemagick jq
    # lucent-config is GTK 4 through PyGObject.
    python-gobject
    # The bar and the dock: config/lucent-shell.
    quickshell
)
PKGS_FONTS=(
    ttf-jetbrains-mono ttf-jetbrains-mono-nerd
    ttf-nerd-fonts-symbols ttf-nerd-fonts-symbols-mono
    otf-font-awesome
    noto-fonts noto-fonts-emoji noto-fonts-cjk
)
# gnome-themes-extra provides Adwaita-dark for GTK 3, which theme.sh selects.
PKGS_THEME=( papirus-icon-theme adwaita-icon-theme gnome-themes-extra gtk3 gtk4 )
PKGS_APPS=( firefox neovim vim )
PKGS_SHELL=( fastfetch btop ripgrep fd bat eza fzf zoxide starship bash-completion lazygit )
PKGS_LOGIN=( sddm )
PKGS_BLUETOOTH=( bluez bluez-utils blueman )
PKGS_GAMING=( steam gamemode lib32-gamemode mangohud )
