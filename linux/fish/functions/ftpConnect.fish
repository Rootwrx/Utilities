function ftpConnect --wraps='lftp ftp://android:android@192.168.1.13:2221' --description 'alias ftpConnect=lftp ftp://android:android@192.168.1.13:2221'
    lftp ftp://android:android@192.168.1.13:2221 $argv
end
