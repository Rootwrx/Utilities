function net --wraps='sudo airmon-ng stop wlp2s0mon && systemctl restart wpa_supplicant.service && systemctl restart NetworkManager.service' --wraps='systemctl restart wpa_supplicant.service && systemctl restart NetworkManager.service && sudo airmon-ng stop wlp2s0mon' --description 'alias net=systemctl restart wpa_supplicant.service && systemctl restart NetworkManager.service && sudo airmon-ng stop wlp2s0mon'
    systemctl restart wpa_supplicant.service && systemctl restart NetworkManager.service && sudo airmon-ng stop wlp2s0mon $argv
end
