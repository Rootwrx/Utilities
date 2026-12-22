#!/usr/bin/env fish
# Save system and user configs into the Utilities repo.
# Usage: fish save_configs.fish [destination]
# Passwords and keys (ssh, gpg, Wi-Fi, git credentials) are deliberately left out.

set dest $argv[1]
test -n "$dest"; or set dest $HOME/Utilities/linux/configs

set system_items \
    /etc/fstab \
    /etc/pacman.conf \
    /etc/makepkg.conf \
    /etc/mkinitcpio.conf \
    /etc/default/grub \
    /etc/locale.conf \
    /etc/locale.gen \
    /etc/vconsole.conf \
    /etc/hostname \
    /etc/hosts \
    /etc/environment \
    /etc/fonts/local.conf \
    /etc/modprobe.d \
    /etc/modules-load.d \
    /etc/sysctl.d \
    /etc/udev/rules.d \
    /etc/sddm.conf \
    /etc/sddm.conf.d

set home_items \
    .config/fontconfig \
    .config/fish \
    .config/starship.toml \
    .config/micro \
    .config/environment.d \
    .gitconfig \
    .bashrc

function save --argument-names from to
    if not test -e $from
        echo "skip     $from"
        return
    end
    rm -rf -- $to
    mkdir -p (path dirname $to)
    if cp -rL -- $from $to
        echo "saved    $from"
    else
        echo "FAILED   $from"
    end
end

mkdir -p $dest/etc $dest/home $dest/packages; or exit 1

for item in $system_items
    save $item $dest$item
end

for item in $home_items
    save $HOME/$item $dest/home/$item
end

# fish_variables can hold exported tokens
rm -f -- $dest/home/.config/fish/fish_variables

pacman -Qqen >$dest/packages/pacman.txt
pacman -Qqem >$dest/packages/aur.txt
systemctl list-unit-files --state=enabled --no-legend >$dest/packages/services.txt
fc-list : family | sort -u >$dest/packages/fonts.txt

echo "Done: $dest"
