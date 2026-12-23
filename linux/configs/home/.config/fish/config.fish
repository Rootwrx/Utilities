## Set values

# Scale the UI for Linux GUI apps
set -gx GDK_SCALE 2
set -gx GDK_DPI_SCALE 1

# Optional: Add QT scaling if you use Qt-based apps
set -gx QT_SCALE_FACTOR 2

# Hide welcome message & ensure we are reporting fish as shell
set fish_greeting
set VIRTUAL_ENV_DISABLE_PROMPT "1"
set -x SHELL /usr/bin/fish

# Use bat for man pages
set -xU MANPAGER "sh -c 'col -bx | bat -l man -p'"
set -xU MANROFFOPT "-c"

# Hint to exit PKGBUILD review in Paru
set -x PARU_PAGER "less -P \"Press 'q' to exit the PKGBUILD review.\""

# Set settings for https://github.com/franciscolourenco/done
set -U __done_min_cmd_duration 10000
set -U __done_notification_urgency_level low

## Environment setup
# SDDM starts its greeter on X11; DISPLAY can leak into the Wayland session.
# startplasma-wayland aborts immediately when DISPLAY is set, so drop it here too.
# if test "$XDG_SESSION_TYPE" = wayland
   # set -e DISPLAY
   # set -e XAUTHORITY
# end

# Apply .profile: use this to put fish compatible .profile stuff in
if test -f ~/.fish_profile
  source ~/.fish_profile
end

# Add ~/.local/bin to PATH
if test -d ~/.local/bin
    if not contains -- ~/.local/bin $PATH
        set -p PATH ~/.local/bin
    end
end

# Add depot_tools to PATH
if test -d ~/Applications/depot_tools
    if not contains -- ~/Applications/depot_tools $PATH
        set -p PATH ~/Applications/depot_tools
    end
end

## Starship prompt
if status --is-interactive
   source ("/usr/bin/starship" init fish --print-full-init | psub)
end

## Functions
# Functions needed for !! and !$ https://github.com/oh-my-fish/plugin-bang-bang
function __history_previous_command
  switch (commandline -t)
  case "!"
    commandline -t $history[1]; commandline -f repaint
  case "*"
    commandline -i !
  end
end

function __history_previous_command_arguments
  switch (commandline -t)
  case "!"
    commandline -t ""
    commandline -f history-token-search-backward
  case "*"
    commandline -i '$'
  end
end

if [ "$fish_key_bindings" = fish_vi_key_bindings ];
  bind -Minsert ! __history_previous_command
  bind -Minsert '$' __history_previous_command_arguments
else
  bind ! __history_previous_command
  bind '$' __history_previous_command_arguments
end

# Fish command history
function history
    builtin history --show-time='%F %T '
end

function backup --argument filename
    cp $filename $filename.bak
end

# Copy DIR1 DIR2
function copy
    set count (count $argv | tr -d \n)
    if test "$count" = 2; and test -d "$argv[1]"
	set from (echo $argv[1] | string trim --right --chars=/)
	set to (echo $argv[2])
        command cp -r $from $to
    else
        command cp $argv
    end
end

# Cleanup local orphaned packages
function cleanup
    while pacman -Qdtq
        sudo pacman -R (pacman -Qdtq)
        if test "$status" -eq 1
           break
        end
    end
end

## Useful aliases
# Replace ls with eza
alias ls 'eza --group-directories-first'
# alias ls 'eza -l --group-directories-first' # preferred listing
alias lsz 'eza -l --total-size --group-directories-first' # include file size
alias la 'eza -a --group-directories-first'  # all files and dirs
alias ll 'eza -l --group-directories-first'  # long format
alias lt 'eza -T --group-directories-first' # tree listing
alias l. 'eza -ld --group-directories-first .*' # show only dotfiles

# Replace some more things with better alternatives
alias cat 'bat --style header,snip,changes'

# if not test -x /usr/bin/yay; and test -x /usr/bin/paru
#     alias yay 'paru'
# end

# Common use
alias .. 'cd ..'
alias ... 'cd ../..'
alias .... 'cd ../../..'
alias ..... 'cd ../../../..'
alias ...... 'cd ../../../../..'
alias big 'expac -H M "%m\t%n" | sort -h | nl'     # Sort installed packages according to size in MB (expac must be installed)
alias dir 'dir --color=auto'
alias fixpacman 'sudo rm /var/lib/pacman/db.lck'
alias gitpkg 'pacman -Q | grep -i "\-git" | wc -l' # List amount of -git packages
alias grep 'ugrep --color=auto'
alias egrep 'ugrep -E --color=auto'
alias fgrep 'ugrep -F --color=auto'
alias grubup 'sudo update-grub'
alias hw 'hwinfo --short'                          # Hardware Info
alias ip 'ip -color'
alias psmem 'ps auxf | sort -nr -k 4'
alias psmem10 'ps auxf | sort -nr -k 4 | head -10'
alias rmpkg 'sudo pacman -Rdd'
alias tarnow 'tar -acf '
alias untar 'tar -zxvf '
alias upd '/usr/bin/garuda-update'
alias vdir 'vdir --color=auto'
alias  wget 'wget -c '

# Get fastest mirrors
abbr -a mirror 'sudo reflector -f 30 -l 30 --number 10 --verbose --save /etc/pacman.d/mirrorlist'
abbr -a mirrora 'sudo reflector --latest 50 --number 20 --sort age --save /etc/pacman.d/mirrorlist'
abbr -a mirrord 'sudo reflector --latest 50 --number 20 --sort delay --save /etc/pacman.d/mirrorlist'
abbr -a mirrors 'sudo reflector --latest 50 --number 20 --sort score --save /etc/pacman.d/mirrorlist'

# Help people new to Arch
abbr -a tb 'nc termbin.com 9999'
abbr -a helpme 'echo "To print basic information about a command use tldr <command>"'
abbr -a pacdiff 'sudo -H DIFFPROG=meld pacdiff'

# Get the error messages from journalctl
abbr -a jctl 'journalctl -p 3 -xb'

# Recent installed packages
abbr -a rip 'expac --timefmt="%Y-%m-%d %T" "%l\t%n %v" | sort | tail -200 | nl'


# pacman aliases

abbr -a S 'sudo pacman -S'
abbr -a Sy 'sudo pacman -Sy'
abbr -a Suu 'sudo pacman -Suu'
abbr -a Rns 'sudo pacman -Rns'                           
## Run fastfetch if session is interactive
# if status --is-interactive && type -q fastfetch
#    fastfetch --config mokka.jsonc
# end


abbr -a lamp 'systemctl start mariadb.service httpd.service'



function cpp_run
    if test (count $argv) -eq 0
        echo "Usage: cpp_run file.cpp"
        return 1
    end

    set file $argv[1]
    set output (string replace -r '\.cpp$' '' $file)

    g++ $file -o $output
    if test $status -eq 0
        # echo "Compilation successful. Running..."
        ./$output
        rm ./$output
    else
        echo "Compilation failed."
    end
end

function jee-deploy
    set APP_NAME (basename (pwd))
    set GF_AUTO /home/hex0r/servers/glassfish/glassfish/domains/domain1/autodeploy/

    echo "Building $APP_NAME..."
    ./gradlew clean war

    if test $status -ne 0
        echo "Build failed"
        return 1
    end

    rm -f $GF_AUTO/$APP_NAME.war
    cp build/libs/$APP_NAME.war $GF_AUTO/

    if test $status -eq 0
        echo "Deployed $APP_NAME successfully"
        sleep 3
        xdg-open http://localhost:8080/$APP_NAME/
    end
end








# git aliases

# The Basics
abbr -a g git
abbr -a gs 'git status -sb'
abbr -a ga 'git add'
abbr -a gc 'git commit -m'
abbr -a gca 'git commit --amend'
abbr -a gp 'git push'
abbr -a gl 'git pull'

# Inspect any object (commit, tree, blob)
abbr -a gins 'git cat-file -p'

# View the tree of the current commit
abbr -a gtree 'git ls-tree -r -t --long --abbrev HEAD'

# See the raw metadata of the last commit
abbr -a graw 'git log -1 --pretty=raw'


# The "Big Picture" graph
abbr -a glog 'git log --graph --oneline --decorate --all'

# What changed in the last commit?
abbr -a gdiff 'git diff HEAD^ HEAD'

# Switch branches quickly
abbr -a gco 'git checkout'
abbr -a gb 'git branch'

# Undo the last commit but keep your changes staged
abbr -a guncommit 'git reset --soft HEAD~1'

# Completely wipe uncommitted changes (Be careful!)
abbr -a ghard 'git reset --hard HEAD'




# $$$$$$$$$$$$$$$$$$$$$$$$$$$
#                  DOCKER 
# $$$$$$$$$$$$$$$$$$$$$$$$$$$

abbr -a  d 'docker'
abbr -a  dkc 'docker compose'
abbr -a  dps 'docker ps'
abbr -a  di= 'docker images'
abbr -a  drm 'docker rm'
abbr -a  drmi 'docker rmi'
abbr -a  dex 'docker exec -it'

abbr -a start 'systemctl start'
abbr -a stop 'systemctl stop'
abbr -a status 'systemctl status'
abbr -a restart 'systemctl restart'




function pdfcompress --description "Compress PDF with Ghostscript"
    if test (count $argv) -ne 1
        echo "Usage: pdfcompress file.pdf"
        return 1
    end

    set input $argv[1]

    if not test -f "$input"
        echo "File not found: $input"
        return 1
    end

    set basename (path change-extension "" "$input")
    set output "{$basename}_cp.pdf"

    ghostscript -sDEVICE=pdfwrite \
       -dCompatibilityLevel=1.4 \
       -dPDFSETTINGS=/ebook \
       -dNOPAUSE \
       -dQUIET \
       -dBATCH \
       -sOutputFile="$output" \
       "$input"

    and echo "Compressed PDF saved as: $output"
end


set -x QT_AUTO_SCREEN_SCALE_FACTOR 1
set -e QT_SCALE_FACTOR



function compress_video
    if test (count $argv) -ne 2
        echo "Usage: compress_video <crf> <video>"
        return 1
    end

    set crf $argv[1]
    set input $argv[2]

    set dir (dirname "$input")
    set filename (basename "$input")
    set name (path change-extension '' "$filename")

    set output "$dir/$name""_CRF$crf.mp4"

    ffmpeg -i "$input" \
        -c:v libx264 \
        -crf "$crf" \
        -preset slow \
        -c:a aac \
        -b:a 24k \
        -threads 0 \
        # -b:a 128k \
        "$output"
end

function sudo
    if test "$argv[1]" = micro
        command sudo env \
            XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR \
            WAYLAND_DISPLAY=$WAYLAND_DISPLAY \
            $argv
    else
        command sudo $argv
    end
end


alias sudo='sudo -E'

# source ~/.venvs/global/bin/activate.fish
# for -preset
# ultrafast  ← lowest CPU, largest file
# superfast
# veryfast
# faster
# fast
# medium
# slow       ← good
# slower     ← more CPU
# veryslow   ← maximum CPU/time, smallest file
