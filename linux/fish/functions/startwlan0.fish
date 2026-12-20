function startwlan0 --wraps='sudo airmon-ng start wlan0' --description 'alias startwlan0=sudo airmon-ng start wlan0'
    sudo airmon-ng start wlan0 $argv
end
