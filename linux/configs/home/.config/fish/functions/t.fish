function t --wraps='erd -H -I -L 2 -s size --dir-order first --layout inverted' --description 'alias t erd -H -I -L 2 -s size --dir-order first --layout inverted'
    erd -H -I -L 2 -s size --dir-order first --layout inverted $argv
end
