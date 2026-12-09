' Launch kbdrecv.ps1 with no console window.
' Used by the KbdRelay scheduled task (runs at logon, highest privileges).

Set fso = CreateObject("Scripting.FileSystemObject")
Set sh  = CreateObject("WScript.Shell")

dir  = fso.GetParentFolderName(WScript.ScriptFullName)
ps1  = dir & "\kbdrecv.ps1"

If Not fso.FileExists(ps1) Then
    WScript.Quit 1
End If

sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File """ & ps1 & """", 0, False
