function startbluetooth --wraps='systemctl start bluetooth.socket' --wraps='systemctl start bluetooth.service' --description 'alias startbluetooth=systemctl start bluetooth.service'
    systemctl start bluetooth.service $argv
end
