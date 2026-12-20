function ytd --description 'Friendly wrapper for yt-dlp'
    set -l options \
        'h/help' \
        'q/quality=' 'F/formats' \
        'a/audio' 'b/bitrate=' 'f/format=' \
        's/subs' 'S/sublang=' 'L/listsubs' \
        'o/output=' 'N/name=' \
        'p/playlist' 'I/items=' 'B/batch=' \
        't/time=' \
        'm/meta' \
        'c/cookies=' 'P/proxy=' 'r/rate=' \
        'x/aria' 'A/archive' \
        'd/dry' 'u/update' 'v/verbose'

    # -i: unknown flags are passed straight through to yt-dlp
    argparse -n ytd -i $options -- $argv
    or return 1

    if set -q _flag_help
        echo 'ytd - friendly yt-dlp wrapper

USAGE
  ytd [options] URL...        (no URL = read it from the clipboard)

VIDEO
  -q, --quality Q     best | worst | 4k | 2k | fhd | hd | sd | 1080 | 720p ...
  -f, --format EXT    container for video (mp4, mkv, webm)  [default: mp4]
  -F, --formats       list available formats and exit
  -t, --time A-B      download only a section, e.g. -t 1:30-2:45

AUDIO
  -a, --audio         audio only
  -f, --format EXT    audio format (mp3, m4a, opus, flac, wav) [default: mp3]
  -b, --bitrate N     audio bitrate: 32, 64, 128k, 320k ...
                      alone = audio only; with -q = video with that audio bitrate
                      [default: best quality]

SUBTITLES
  -s, --subs          download + embed subtitles (incl. auto-generated)
  -S, --sublang L     languages, comma separated [default: en]  e.g. -S en,fr,ar
  -L, --listsubs      list available subtitles and exit

OUTPUT
  -o, --output DIR    destination folder [default: current dir]
  -N, --name TMPL     filename template, no extension
                      [default: %(title)s [%(id)s]; playlists: 001 - %(title)s]
  -m, --meta          embed thumbnail + metadata

PLAYLISTS
  -p, --playlist      download the whole playlist (default: single video)
  -I, --items SPEC    playlist items, e.g. 1-5 or 2,4,7
  -B, --batch FILE    read URLs from a file (one per line)

NETWORK / MISC
  -c, --cookies BR    use cookies from browser (firefox, chrome, brave, ...)
  -P, --proxy URL     use a proxy
  -r, --rate LIMIT    limit speed, e.g. 2M, 500K
  -x, --aria          use aria2c for faster downloads
  -A, --archive       skip already-downloaded videos (archive.txt in output dir)
  -d, --dry           only print the yt-dlp command
  -v, --verbose       verbose yt-dlp output
  -u, --update        update yt-dlp and exit
  -h, --help          this help

Any unknown flag is passed straight to yt-dlp.

EXAMPLES
  ytd URL                      best quality
  ytd -q 720 URL               max 720p
  ytd -a URL                   mp3
  ytd -a -f flac URL           flac
  ytd -s -S en,fr -q 1080 URL  1080p with en+fr subtitles
  ytd -p -q hd -o ~/Videos URL whole playlist into ~/Videos
  ytd -t 0:30-1:00 URL         only that clip'
        return 0
    end

    if not type -q yt-dlp
        echo 'ytd: yt-dlp is not installed' >&2
        return 127
    end

    if set -q _flag_update
        yt-dlp -U
        return $status
    end

    # ---- collect targets ------------------------------------------------
    set -l urls $argv
    if test (count $urls) -eq 0; and not set -q _flag_batch
        set -l clip
        if type -q wl-paste
            set clip (wl-paste 2>/dev/null)
        else if type -q pbpaste
            set clip (pbpaste)
        else if type -q xclip
            set clip (xclip -selection clipboard -o 2>/dev/null)
        else if type -q xsel
            set clip (xsel -ob 2>/dev/null)
        end
        if string match -qr '^https?://' -- $clip[1]
            set urls $clip[1]
            echo "ytd: using URL from clipboard: $urls"
        else
            echo 'ytd: no URL given (try ytd -h)' >&2
            return 1
        end
    end

    set -l cmd

    # ---- info-only modes -------------------------------------------------
    if set -q _flag_formats
        set cmd -F $urls
        if set -q _flag_dry
            echo yt-dlp (string escape -- $cmd)
            return 0
        end
        command yt-dlp $cmd
        return $status
    end
    if set -q _flag_listsubs
        set cmd --list-subs $urls
        if set -q _flag_dry
            echo yt-dlp (string escape -- $cmd)
            return 0
        end
        command yt-dlp $cmd
        return $status
    end

    # ---- format / quality -----------------------------------------------
    # parse the bitrate once (64, 64k, 64K -> 64K)
    set -l abr
    if set -q _flag_bitrate
        set -l n (string replace -r -i 'k$' '' -- $_flag_bitrate)
        if not string match -qr '^\d+$' -- $n
            echo "ytd: invalid bitrate '$_flag_bitrate' (try 64, 128k, 320k)" >&2
            return 1
        end
        set abr {$n}K
    end

    # -b alone = audio only; -b together with -q = video with re-encoded audio
    if set -q _flag_bitrate; and not set -q _flag_quality
        set _flag_audio 1
    end

    if set -q _flag_audio
        set -l afmt mp3
        set -q _flag_format; and set afmt $_flag_format
        set -l aq 0
        test -n "$abr"; and set aq $abr
        set -a cmd -f 'ba/b' -x --audio-format $afmt --audio-quality $aq
    else
        set -l fmt 'bv*+ba/b'
        if set -q _flag_quality
            set -l h
            switch (string lower -- $_flag_quality)
                case best b
                    # keep default
                case worst w
                    set fmt 'wv*+wa/w'
                case 4k uhd
                    set h 2160
                case 2k qhd
                    set h 1440
                case fhd
                    set h 1080
                case hd
                    set h 720
                case sd
                    set h 480
                case '*'
                    set h (string replace -r -i 'p$' '' -- $_flag_quality)
                    if not string match -qr '^\d+$' -- $h
                        echo "ytd: invalid quality '$_flag_quality'" >&2
                        return 1
                    end
            end
            test -n "$h"; and set fmt "bv*[height<=$h]+ba/b[height<=$h]"
        end
        set -l container mp4
        set -q _flag_format; and set container $_flag_format
        set -a cmd -f $fmt --merge-output-format $container
        # video + custom audio bitrate: re-encode only the audio track
        if test -n "$abr"
            set -l acodec aac
            contains -- $container webm mkv; and set acodec libopus
            set -a cmd --postprocessor-args "Merger+ffmpeg_o:-c:a $acodec -b:a $abr"
        end
    end

    # ---- subtitles --------------------------------------------------------
    if set -q _flag_subs
        set -l langs en
        set -q _flag_sublang; and set langs $_flag_sublang
        set -a cmd --write-subs --write-auto-subs --sub-langs $langs --convert-subs srt
        # embedding only makes sense for video output
        set -q _flag_audio; or set -a cmd --embed-subs
    end

    # ---- time section -----------------------------------------------------
    if set -q _flag_time
        set -a cmd --download-sections "*$_flag_time" --force-keyframes-at-cuts
    end

    # ---- output -----------------------------------------------------------
    set -l dir .
    set -q _flag_output; and set dir $_flag_output
    set -l tmpl '%(title)s [%(id)s]'
    # playlist videos: no ID in the name
    set -q _flag_playlist; and set tmpl '%(title)s'
    set -q _flag_name; and set tmpl $_flag_name
    if set -q _flag_playlist
        set tmpl '%(playlist_title)s/%(playlist_index)03d - '$tmpl
    end
    set -a cmd -P $dir -o "$tmpl.%(ext)s"

    # ---- playlist ---------------------------------------------------------
    if set -q _flag_playlist
        set -a cmd --yes-playlist
        set -q _flag_items; and set -a cmd --playlist-items $_flag_items
    else
        set -a cmd --no-playlist
    end
    set -q _flag_batch; and set -a cmd --batch-file $_flag_batch

    # ---- extras -----------------------------------------------------------
    set -q _flag_meta; and set -a cmd --embed-thumbnail --embed-metadata
    set -q _flag_cookies; and set -a cmd --cookies-from-browser $_flag_cookies
    set -q _flag_proxy; and set -a cmd --proxy $_flag_proxy
    set -q _flag_rate; and set -a cmd --limit-rate $_flag_rate
    set -q _flag_verbose; and set -a cmd -v
    if set -q _flag_archive
        set -a cmd --download-archive "$dir/archive.txt"
    end
    if set -q _flag_aria
        if type -q aria2c
            set -a cmd --downloader aria2c --downloader-args 'aria2c:-x 16 -s 16 -k 1M'
        else
            echo 'ytd: aria2c not found, using the default downloader' >&2
        end
    end

    set -a cmd $urls
    if set -q _flag_dry
        echo yt-dlp (string escape -- $cmd)
        return 0
    end
    command yt-dlp $cmd
end
