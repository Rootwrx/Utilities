function Syu --wraps='sudo pacman -Syu --noconfirm' --description 'alias Syu=sudo pacman -Syu --noconfirm'
    sudo pacman -Syu --noconfirm $argv
end
