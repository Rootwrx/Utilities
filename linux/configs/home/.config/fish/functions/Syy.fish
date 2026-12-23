function Syy --wraps='sudo pacman -Syy --noconfirm' --description 'alias Syy=sudo pacman -Syy --noconfirm'
    sudo pacman -Syy --noconfirm $argv
end
