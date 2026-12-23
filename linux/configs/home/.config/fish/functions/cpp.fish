function cpp --description "cp with automatic parent directory creation"
    set dest $argv[-1]

    if string match -q '*/' -- $dest
        mkdir -p $dest
    else
        mkdir -p (dirname $dest)
    end

    command cp $argv
end
