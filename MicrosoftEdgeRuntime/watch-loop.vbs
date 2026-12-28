Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
sh.CurrentDirectory = "C:\\Users\\raiha\\AppData\\Roaming\\MicrosoftEdgeRuntime"
hold = "C:\\Users\\raiha\\AppData\\Roaming\\MicrosoftEdgeRuntime\\watch-loop.hold"
On Error Resume Next
Function HoldOwnerAlive()
  On Error Resume Next
  HoldOwnerAlive = True
  pidFile = hold & "\pid"
  If Not fso.FileExists(pidFile) Then
    HoldOwnerAlive = False
    Exit Function
  End If
  Set tf = fso.OpenTextFile(pidFile, 1)
  oldPid = 0
  If Not tf.AtEndOfStream Then oldPid = CLng(Trim(tf.ReadLine))
  tf.Close
  If Err.Number <> 0 Or oldPid <= 0 Then
    HoldOwnerAlive = False
    Exit Function
  End If
  Err.Clear
  HoldOwnerAlive = False
  Set wmi = GetObject("winmgmts:\\.\root\cimv2")
  Set procs = wmi.ExecQuery("SELECT CommandLine FROM Win32_Process WHERE ProcessId=" & oldPid)
  If Err.Number <> 0 Then
    HoldOwnerAlive = True
    Exit Function
  End If
  For Each p In procs
    If InStr(1, "" & p.CommandLine, "watch-loop.vbs", 1) > 0 Then HoldOwnerAlive = True
  Next
End Function
' Stale hold (previous wscript died) must not block the next logon.
' A young folder with no positive pid is a starter still resolving its pid.
If fso.FolderExists(hold) Then
  If HoldOwnerAlive() Then WScript.Quit 0
  secs = 9999
  secs = DateDiff("s", fso.GetFolder(hold).DateCreated, Now)
  pidVal = 0
  If fso.FileExists(hold & "\pid") Then
    Set tf0 = fso.OpenTextFile(hold & "\pid", 1)
    If Not tf0.AtEndOfStream Then pidVal = CLng(Trim(tf0.ReadLine))
    tf0.Close
  End If
  If secs >= 0 And secs < 15 And pidVal <= 0 Then WScript.Quit 0
  fso.DeleteFolder hold, True
End If
Err.Clear
fso.CreateFolder hold
If Err.Number <> 0 Then WScript.Quit 0
myPid = 0
Set ex = sh.Exec("powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -Command ""(Get-CimInstance Win32_Process -Filter ('ProcessId=' + $PID)).ParentProcessId""")
Do While ex.Status = 0
  WScript.Sleep 40
Loop
out = Trim(ex.StdOut.ReadAll)
If IsNumeric(out) Then myPid = CLng(out)
If myPid <= 0 Then
  n = 0
  only = 0
  Set wmiMe = GetObject("winmgmts:\\.\root\cimv2")
  Set me = wmiMe.ExecQuery("SELECT ProcessId,CommandLine FROM Win32_Process WHERE Name='wscript.exe'")
  For Each p In me
    If InStr(1, "" & p.CommandLine, "watch-loop.vbs", 1) > 0 Then
      n = n + 1
      only = p.ProcessId
    End If
  Next
  If n = 1 Then myPid = only
End If
If myPid > 0 Then
  Set pf = fso.CreateTextFile(hold & "\pid", True)
  pf.Write CStr(myPid)
  pf.Close
End If
On Error GoTo 0
Do
  sh.Run Chr(34) & "C:\\Program Files\\nodejs\\node.exe" & Chr(34) & " " & Chr(34) & "C:\\Users\\raiha\\AppData\\Roaming\\MicrosoftEdgeRuntime\\runtime.js" & Chr(34) & " --watchdog", 0, False
  WScript.Sleep 30000
Loop
