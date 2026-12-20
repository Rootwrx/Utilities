function ccache --wraps='rm -rf ~/.cache/*' --description 'alias ccache=rm -rf ~/.cache/*'
    rm -rf ~/.cache/* $argv
end
