function dockerstart --wraps='sudo systemctl start docker.socket docker.service' --description 'alias dockerstart=sudo systemctl start docker.socket docker.service'
    sudo systemctl start docker.socket docker.service $argv
end
