function managed --wraps='sudo airmon-ng stop wlan0mon' --description 'alias managed=sudo airmon-ng stop wlan0mon'
    sudo airmon-ng stop wlan0mon $argv
end
