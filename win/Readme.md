Here's the corrected and completed version formatted as a clean `README.md` (your exact `Utilites` folder spelling is kept so the paths stay valid):


## ScrollDesktops.ahk

Switches virtual desktops using the mouse wheel while hovering over the desktop or taskbar.

- **Requires:** [AutoHotkey](https://www.autohotkey.com/)
- **Auto-start (PowerShell):**

  # AutoHotkey v2 (default)
  Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "ScrollDesktops" -Value '"C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" "C:\Users\hex0r\Music\Utilites\ScrollDesktops.ahk"'

  *(If you use AutoHotkey v1, replace `v2\AutoHotkey64.exe` with `AutoHotkey.exe`.)*
- **Start now (PowerShell):**
 
  Start-Process "C:\Users\hex0r\Music\Utilites\ScrollDesktops.ahk"


## chatai.py

ChatAI is a small Windows widget that adds a button to the taskbar next to the tray and opens ChatGPT or Claude in a compact, always-on-top window. It stays pinned to the bottom-right corner, hides when you click outside unless pinned, lets you switch services from the header, can free each service's memory when it's not in use, and starts automatically with Windows.

- **Requires:** Python 3 and PySide6

  pip install PySide6

- **Auto-start:** Enabled automatically on the first run (toggle via right-click → **Start with Windows**). If you move the script, run it once to update the startup path.
- **Start now in the background (PowerShell):**
  
  Start-Process "C:\Users\hex0r\AppData\Local\Python\pythoncore-3.14-64\pythonw.exe" -ArgumentList '"C:\Users\hex0r\Music\Utilites\chatai.py"'

- **Start with console for debugging (PowerShell):**
 
  python "C:\Users\hex0r\Music\Utilites\chatai.py"



