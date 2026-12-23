function stopbluetooth --wraps='systemctl stop bluetooth.service' --description 'alias stopbluetooth=systemctl stop bluetooth.service'
    systemctl stop bluetooth.service $argv
end
