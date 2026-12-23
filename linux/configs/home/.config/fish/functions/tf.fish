function tf --wraps='erd -H -I -s size --dir-order first --layout inverted --hidden --no-git' --description 'alias tf erd -H -I -s size --dir-order first --layout inverted --hidden --no-git'
    erd -H -I -s size --dir-order first --layout inverted --hidden --no-git $argv
end
