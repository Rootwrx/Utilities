function stopglassfish --wraps='asadmin stop-domain' --description 'alias stopglassfish=asadmin stop-domain'
    asadmin stop-domain $argv
end
