function ls --wraps='eza -l --group-directories-first' --wraps=eza --description 'alias ls=eza'
    eza $argv
end
