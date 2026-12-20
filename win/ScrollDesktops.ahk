#Requires AutoHotkey v2.0
#SingleInstance Force
#UseHook True

; Fullscreen apps/games are often run as administrator. A non-elevated script
; cannot intercept the wheel or send keys while such a window is active, so
; relaunch this script as administrator (one UAC prompt at start).
if !A_IsAdmin {
    try {
        Run '*RunAs "' A_ScriptFullPath '"'
        ExitApp
    }
}

CoordMode "Mouse", "Screen"

; Switch virtual desktops with the mouse wheel.
; Wheel up = previous desktop, wheel down = next desktop.
; Works when:
;   1) the mouse is over the desktop or taskbar
;   2) the mouse is in one of the 4 screen corners (even over a window)
;   3) the mouse is at the top edge of the screen (even over a window)
;   4) Alt is held, anywhere (Alt + wheel), including fullscreen apps

CoolDownMs := 250  ; minimum delay between two switches
CornerSize := 100  ; size (px) of the square corner zones on each monitor
TopEdgeSize := 5   ; height (px) of the top-edge zone on each monitor

#HotIf ShouldScroll()
*WheelUp::SwitchDesktop("Left")
*WheelDown::SwitchDesktop("Right")
#HotIf

ShouldScroll() {
    return GetKeyState("Alt", "P") || MouseInCorner() || MouseAtTopEdge() || MouseOverDesktopOrTaskbar()
}

MouseInCorner() {
    global CornerSize
    MouseGetPos(&mx, &my)
    Loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if (mx < l || mx >= r || my < t || my >= b)
            continue
        ; mouse is on this monitor: is it within CornerSize of a corner?
        nearX := (mx - l < CornerSize) || (r - 1 - mx < CornerSize)
        nearY := (my - t < CornerSize) || (b - 1 - my < CornerSize)
        return nearX && nearY
    }
    return false
}

MouseAtTopEdge() {
    global TopEdgeSize
    MouseGetPos(&mx, &my)
    Loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if (mx < l || mx >= r || my < t || my >= b)
            continue
        ; mouse is on this monitor: is it within TopEdgeSize of its top edge?
        return my - t < TopEdgeSize
    }
    return false
}

MouseOverDesktopOrTaskbar() {
    try {
        MouseGetPos(,, &hwnd, &ctrl)
        cls := WinGetClass("ahk_id " hwnd)
    } catch {
        return false
    }
    ; Progman / WorkerW = desktop, Shell_* = main and secondary taskbars
    if (cls ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$")
        return true
    ; Desktop icon list (some setups report a different top-level window)
    if (ctrl ~= "^(SysListView32|SHELLDLL_DefView)" && cls != "CabinetWClass")
        return true
    ; Wallpaper / widget apps built on WebView2 draw a full-screen window over the
    ; desktop. Count it as the desktop, but only when it fills the screen, so
    ; normal WebView2 apps (Teams, Outlook...) are not affected.
    try {
        exe := WinGetProcessName("ahk_id " hwnd)
        if (exe = "msedgewebview2.exe") {
            WinGetPos(,, &ww, &wh, "ahk_id " hwnd)
            if (ww >= A_ScreenWidth && wh >= A_ScreenHeight - 100)
                return true
        }
    }
    ; Fallback: anything drawn by explorer.exe that is not a folder window or a
    ; dialog is the desktop / taskbar (class names change between Windows builds)
    try exe := WinGetProcessName("ahk_id " hwnd)
    catch
        return false
    return exe = "explorer.exe" && !(cls ~= "^(CabinetWClass|ExploreWClass|#32770)$")
}

; Debug: Ctrl+Alt+D shows what is under the mouse. Hover the desktop first.
^!d:: {
    MouseGetPos(&mx, &my, &hwnd, &ctrl)
    ToolTip("class: " WinGetClass("ahk_id " hwnd)
        . "`nexe: " WinGetProcessName("ahk_id " hwnd)
        . "`ncontrol: " ctrl
        . "`nin corner: " (MouseInCorner() ? "yes" : "no")
        . "`nmouse: " mx "," my)
    SetTimer(() => ToolTip(), -4000)
}

SwitchDesktop(direction) {
    static last := 0
    if (A_TickCount - last < CoolDownMs)
        return
    last := A_TickCount
    ; VMware (and similar VM windows) grab the keyboard and forward Win+Ctrl+Arrow
    ; to the guest OS, so the host never sees it. For those windows, switch with
    ; VirtualDesktopAccessor.dll instead of keystrokes (if the DLL is present).
    if (VMwareIsActive() && SwitchWithDll(direction))
        return
    ; {Blind} + releasing Alt logically: avoids Alt+Win+Ctrl combos and stops the
    ; window's menu bar from being activated when Alt is released afterwards.
    Send "{Blind}{LAlt up}{RAlt up}#^{" direction "}"  ; Win + Ctrl + Left/Right
}

VMwareIsActive() {
    try exe := WinGetProcessName("A")
    catch
        return false
    return exe ~= "i)^(vmware|vmware-vmx|vmplayer|vmware-remotemks|virtualbox|virtualboxvm)\.exe$"
}

; Needs VirtualDesktopAccessor.dll (64-bit) next to this script:
; https://github.com/Ciantic/VirtualDesktopAccessor/releases
SwitchWithDll(direction) {
    static dll := A_ScriptDir "\VirtualDesktopAccessor.dll"
    static h := FileExist(dll) ? DllCall("LoadLibrary", "Str", dll, "Ptr") : 0
    if !h
        return false
    cur := DllCall(dll "\GetCurrentDesktopNumber", "Int")  ; 0-based
    cnt := DllCall(dll "\GetDesktopCount", "Int")
    if (cur < 0 || cnt < 0)
        return false
    target := direction = "Left" ? cur - 1 : cur + 1
    if (target < 0 || target >= cnt)
        return true  ; already at the first/last desktop, nothing to do
    return DllCall(dll "\GoToDesktopNumber", "Int", target, "Int") != -1
}