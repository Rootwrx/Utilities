#!/usr/bin/env fish
# Apply the themes saved by save_all_themes.fish.
# Usage: fish applythemes.fish [saved_folder]

set src $argv[1]
test -n "$src"; or set src $HOME/Utilities/linux/themes/kde
if not test -d $src
    echo "Saved folder not found: $src"
    exit 1
end

set items \
    .config/Kvantum \
    .local/share/plasma/desktoptheme \
    .local/share/plasma/look-and-feel \
    .local/share/plasma/plasmoids \
    .local/share/color-schemes \
    .local/share/aurorae \
    .local/share/icons \
    .icons \
    .local/share/wallpapers \
    .local/share/konsole \
    .config/gtk-3.0 \
    .config/gtk-4.0 \
    .config/kdeglobals \
    .config/kwinrc \
    .config/kwinrulesrc \
    .config/plasmarc \
    .config/plasmashellrc \
    .config/plasma-org.kde.plasma.desktop-appletsrc \
    .config/kcminputrc \
    .config/kscreenlockerrc \
    .config/ksplashrc \
    .config/breezerc \
    .config/konsolerc

set backup $HOME/.theme-backup-(date +%Y%m%d-%H%M%S)

# 1. back up what is there now
for item in $items
    test -e $src/$item; and test -e $HOME/$item; or continue
    mkdir -p (path dirname $backup/$item)
    and cp -a $HOME/$item $backup/$item
    or begin
        echo "Backup failed on $item, nothing was changed"
        exit 1
    end
end

# 2. stop Plasma so it does not overwrite the restored settings
systemctl --user stop plasma-plasmashell.service

# 3. copy the saved files
set failed 0
for item in $items
    if not test -e $src/$item
        echo "skip     $item"
        continue
    end
    mkdir -p (path dirname $HOME/$item)
    if test -d $src/$item
        mkdir -p $HOME/$item
        and cp -a $src/$item/. $HOME/$item/
    else
        cp -a $src/$item $HOME/$item
    end
    if test $status -eq 0
        echo "applied  $item"
    else
        echo "FAILED   $item"
        set failed 1
    end
end

# 4. clear theme caches and reload
find $HOME/.cache -maxdepth 1 \( -name 'plasma_theme_*' -o -name 'ksvg-elements*' -o -name 'icon-cache.kcache' \) -delete
qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1
systemctl --user start plasma-plasmashell.service

echo "Backup of your previous settings: $backup"
test $failed -eq 0; or echo "Some items failed, see above"
echo "Log out and back in to finish applying everything."
