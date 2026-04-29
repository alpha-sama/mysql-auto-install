# Windows MySQL Auto Install

This directory contains a PowerShell script that installs MySQL from the local
`mysql-9.7.0-winx64.zip` package.

## What It Does

- Installs MySQL into `C:\MYSQL`
- Creates `C:\MYSQL\my.ini`
- Initializes the data directory with an empty local root password first
- Registers and starts the Windows service named `MySQL`
- Sets root password to `123456`
- Creates/enables remote root login as `root` from `%`
- Opens Windows Firewall TCP port `3306`
- Adds `C:\MYSQL\bin` to the system `Path`
- Installs Microsoft Visual C++ Redistributable x64 first if MySQL runtime DLLs
  are missing

## Run

Open PowerShell as Administrator in this folder, then run:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\Install-MySQL-Windows.ps1
```

Or right-click `install_mysql.bat` and choose "Run as administrator".

The VC++ runtime installer is included as `vc_redist.x64.exe`. It was downloaded
from Microsoft's official latest x64 redistributable link:

```text
https://aka.ms/vc14/vc_redist.x64.exe
```

If you want to install only the runtime first, right-click
`install_vc_runtime.bat` and choose "Run as administrator".

If `C:\MYSQL` or the `MySQL` service already exists and you are sure it is safe
to replace them, run:

```powershell
.\Install-MySQL-Windows.ps1 -Force
```

The same force mode also works through the batch wrapper:

```cmd
install_mysql.bat -Force
```

You can also right-click `reinstall_mysql_force.bat` and choose "Run as
administrator". This wrapper always passes `-Force`.

## Troubleshooting

If initialization failed once before, run:

```cmd
install_mysql.bat -Force
```

The script prints the latest MySQL `*.err` log from `C:\MYSQL\data` when
`mysqld.exe` fails during initialization. If the VC++ installer asks for a
restart, restart Windows and run `install_mysql.bat -Force` again.

## Login

Local:

```powershell
mysql -uroot -p
```

Remote:

```powershell
mysql -h <server-ip> -P 3306 -uroot -p
```

Password:

```text
123456
```

Remote root login with a weak password is only suitable for a trusted lab or
temporary development machine.
