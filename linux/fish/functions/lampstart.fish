function lampstart --wraps='systemctl start mariadb.service httpd.service' --description 'alias lampstart=systemctl start mariadb.service httpd.service'
    systemctl start mariadb.service httpd.service $argv
end
