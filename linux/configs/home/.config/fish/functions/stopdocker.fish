function stopdocker --wraps='systemctl stop docker.service docker.socket' --description 'alias stopdocker=systemctl stop docker.service docker.socket containerd.service'
    systemctl stop docker.service docker.socket $argv
end
