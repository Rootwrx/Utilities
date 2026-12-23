function monitor --wraps='sudo airmon-ng start wlan0' --description 'alias monitor=sudo airmon-ng start wlan0'
    sudo airmon-ng start wlan0 $argv
end
