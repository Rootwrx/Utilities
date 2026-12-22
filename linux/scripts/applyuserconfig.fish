#!/usr/bin/env fish
# Apply the user configs saved by save_configs.fish. No root files, no sudo.
# Usage: fish applyuserconfig.fish [saved_folder]

set src $argv[1]
test -n "$src"; or set src $HOME/Utilities/linux/configs
if not test -d $src/home
    echo "Saved user configs not found: $src/home"
    exit 1
end

set items \
    .config/fontconfig \
    .config/fish \
    .config/starship.toml \
    .config/micro \
    .config/environment.d \
    .gitconfig \
    .bashrc

set backup $HOME/.config-backup-(date +%Y%m%d-%H%M%S)
set failed 0

for item in $items
    set from $src/home/$item
    set to $HOME/$item
    if not test -e $from
        echo "skip     $item"
        continue
    end

    # back up the current version first
    if test -e $to
        mkdir -p (path dirname $backup/$item)
        and cp -a $to $backup/$item
        or begin
            echo "FAILED   $item (backup failed, left unchanged)"
            set failed 1
            continue
        end
    end

    mkdir -p (path dirname $to)
    if test -d $from
        mkdir -p $to
        and cp -a $from/. $to/
    else
        cp -a $from $to
    end
    if test $status -eq 0
        echo "applied  $item"
    else
        echo "FAILED   $item"
        set failed 1
    end
end

command -q fc-cache; and fc-cache -f

test -d $backup; and echo "Backup of your previous files: $backup"
test $failed -eq 0; or echo "Some items failed, see above"
echo "Open a new terminal to load the changes."
