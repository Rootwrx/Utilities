function tree --wraps='erd -H -L 2 --icons -s size --dir-order first ~/.config' --wraps='erd -H -I -L 2 -s size --dir-order first --layout inverted' --description 'alias tree erd -H -I -L 2 -s size --dir-order first --layout inverted'
    erd -H -I -L 2 -s size --dir-order first --layout inverted $argv
end
