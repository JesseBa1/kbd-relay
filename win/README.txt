KbdRelay 接收端 —— Windows 说明
==================================

里面有什么
----------
  kbdrecv.ps1              接收端主程序
  start-receiver.bat       手动启动（带黑窗口，调试用）
  install-autostart.bat    ★ 装成开机自动运行（只需运行一次）
  uninstall-autostart.bat  卸载开机自动运行
  launch-hidden.vbs        后台静默启动用，安装脚本会自动复制

推荐：直接运行 install-autostart.bat
------------------------------------
1) 双击 install-autostart.bat
2) 弹「你要允许此应用对你的设备进行更改吗」→ 点【是】
3) 看到 Done. 就装好了

装完之后：
  - 每次登录 Windows 自动启动，不用再管
  - 不弹 UAC、不弹黑窗口，完全后台运行
  - 程序会被复制到 %LOCALAPPDATA%\KbdRelay，所以删掉下载文件夹也没关系

日志（出问题先看这里）
----------------------
  %LOCALAPPDATA%\KbdRelay\kbdrecv.log

在文件资源管理器地址栏粘贴 %LOCALAPPDATA%\KbdRelay 就能打开。

日志里正常应该是（IP 会换成你自己的）：
  === start (pid 1234) ===
  local ip: 192.168.1.10
  listening on udp/45789 (elevated)
  connected: 192.168.1.20       ← Mac 连上来时出现

想临时看状态
------------
双击 start-receiver.bat 会打开黑窗口显示连接情况；
但如果后台服务已经在跑，这个窗口会提示
"Another instance is already running" 然后自己关掉——这是正常的。

想彻底卸载
----------
1) 双击 uninstall-autostart.bat（会要一次管理员）
2) 再删掉 %LOCALAPPDATA%\KbdRelay 文件夹

排查
----
- Mac 连不上：检查 Windows 是否有 UDP 45789 入站规则；
  安装脚本和手动启动都会自动加，杀毒软件可能拦掉
- 一直没反应：确认「电源和睡眠」里没有让电脑睡眠
- 计划任务没生效：任务计划程序里找 "KbdRelay"，
  右键「运行」试一次，看「上次运行结果」
