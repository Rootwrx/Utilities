function mysqldocker --wraps='docker stop mysql && docker rm mysql && docker run -d --name mysql -e MYSQL_ROOT_PASSWORD=root -e MYSQL_DATABASE=da -e MYSQL_USER=user -e MYSQL_PASSWORD=user -p 3306:3306 -v ~/docker/mysql/data:/var/lib/mysql mysql:8' --description 'Start MySQL Docker container'
    mkdir -p ~/docker/mysql/data
    docker stop mysql 2>/dev/null
    docker rm mysql 2>/dev/null
    docker run -d \
        --name mysql \
        -e MYSQL_ROOT_PASSWORD=root \
        -e MYSQL_DATABASE=da \
        -e MYSQL_USER=user \
        -e MYSQL_PASSWORD=user \
        -p 3306:3306 \
        -v ~/docker/mysql/data:/var/lib/mysql \
        mysql:8 $argv
end
