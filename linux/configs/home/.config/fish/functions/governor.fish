function governor --wraps='cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor' --description 'alias governor=cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor'
    cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor $argv
end
