function lampstop --wraps='systemctl stop mariadb.service httpd.service' --description 'alias lampstop=systemctl stop mariadb.service httpd.service'
    systemctl stop mariadb.service httpd.service $argv
end
