function startdocker --wraps='systemctl start docker.service' --description 'alias startdocker=systemctl start docker.service'
    systemctl start docker.service $argv
end
