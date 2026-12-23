function statusdocker --wraps='systemctl status docker.service docker.socket' --description 'alias statusdocker=systemctl status docker.service docker.socket'
    systemctl status docker.service docker.socket $argv
end
