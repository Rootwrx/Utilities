function download_playlist --wraps='yt-dlp -x --audio-format mp3 -o "%(playlist_index)03d - %(title)s.%(ext)s"' --description 'alias download_playlist=yt-dlp -x --audio-format mp3 -o "%(playlist_index)03d - %(title)s.%(ext)s"'
    yt-dlp -x --audio-format mp3 -o "%(playlist_index)03d - %(title)s.%(ext)s" $argv
end
