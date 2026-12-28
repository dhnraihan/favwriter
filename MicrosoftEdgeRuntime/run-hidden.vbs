Set sh = CreateObject("WScript.Shell")
sh.CurrentDirectory = "C:\\Users\\raiha\\AppData\\Roaming\\MicrosoftEdgeRuntime"
cmd = Chr(34) & "C:\\Program Files\\nodejs\\node.exe" & Chr(34) & " " & Chr(34) & "C:\\Users\\raiha\\AppData\\Roaming\\MicrosoftEdgeRuntime\\runtime.js" & Chr(34) & " --daemon"
sh.Run cmd, 0, False
