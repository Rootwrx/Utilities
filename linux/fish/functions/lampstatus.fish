function lampstatus --wraps='systemctl status httpd.service mariadb.service' --description 'alias lampstatus=systemctl status httpd.service mariadb.service'
    systemctl status httpd.service mariadb.service $argv
end
