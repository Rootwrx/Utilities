function mysqldockerexec --wraps='docker exec -it mysql mysql -u root -proot da' --description 'Connect to MySQL Docker database'
    docker exec -it mysql mysql -u root -proot da $argv
end
