function global --wraps='source ~/.venvs/global/bin/activate.fish' --wraps='source ~/.venvs/global/bin/activate.fish.fish' --description 'alias global=source ~/.venvs/global/bin/activate.fish'
    source ~/.venvs/global/bin/activate.fish $argv
end
