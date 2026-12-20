function dockerstop --wraps='systemctl stop docker.socket docker.service' --wraps='sudo systemctl stop docker.socket docker.service' --description 'alias dockerstop=sudo systemctl stop docker.socket docker.service'
    sudo systemctl stop docker.socket docker.service $argv
end
