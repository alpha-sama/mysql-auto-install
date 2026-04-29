param(
    [string]$ZipPath = (Join-Path $PSScriptRoot "mysql-9.7.0-winx64.zip"),
    [string]$InstallDir = "C:\MYSQL",
    [string]$ServiceName = "MySQL",
    [string]$RootPassword = "123456",
    [int]$Port = 3306,
    [string]$VcRedistPath = (Join-Path $PSScriptRoot "vc_redist.x64.exe"),
    [string]$VcRedistUrl = "https://aka.ms/vc14/vc_redist.x64.exe",
    [switch]$Force
)

$ErrorActionPreference = "Stop"
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -Scope Global -ErrorAction SilentlyContinue) {
    $Global:PSNativeCommandUseErrorActionPreference = $false
}

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw "Please run this script in an elevated PowerShell window."
    }
}

function Get-MissingVisualCRuntimeFiles {
    $system32 = Join-Path $env:WINDIR "System32"
    $requiredFiles = @(
        "msvcp140.dll",
        "vcruntime140.dll",
        "vcruntime140_1.dll"
    )

    return @($requiredFiles | Where-Object {
        -not (Test-Path -LiteralPath (Join-Path $system32 $_))
    })
}

function Install-VisualCRuntimeIfMissing {
    $missingFiles = Get-MissingVisualCRuntimeFiles

    if ($missingFiles.Count -eq 0) {
        return
    }

    Write-Host "Missing Microsoft Visual C++ Redistributable x64 runtime files: $($missingFiles -join ', ')"

    if (-not (Test-Path -LiteralPath $VcRedistPath)) {
        Write-Host "Downloading Microsoft Visual C++ Redistributable x64 ..."
        Invoke-WebRequest -Uri $VcRedistUrl -OutFile $VcRedistPath -UseBasicParsing
    }

    Write-Host "Installing Microsoft Visual C++ Redistributable x64 ..."
    $process = Start-Process -FilePath $VcRedistPath -ArgumentList @("/install", "/quiet", "/norestart") -Wait -PassThru
    if ($process.ExitCode -notin @(0, 3010)) {
        throw "Microsoft Visual C++ Redistributable x64 installer failed with exit code $($process.ExitCode)."
    }

    $missingAfterInstall = Get-MissingVisualCRuntimeFiles
    if ($missingAfterInstall.Count -gt 0) {
        throw "Microsoft Visual C++ Redistributable x64 installed, but these files are still missing: $($missingAfterInstall -join ', '). Restart Windows, then re-run this script with -Force."
    }

    if ($process.ExitCode -eq 3010) {
        Write-Warning "Microsoft Visual C++ Redistributable requested a restart. If MySQL still fails, restart Windows and re-run this script with -Force."
    }
}

function Invoke-Checked {
    param(
        [string]$FilePath,
        [string[]]$Arguments,
        [string]$ErrorLogDirectory = ""
    )

    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        $exitCode = $LASTEXITCODE
        if ($ErrorLogDirectory -and (Test-Path -LiteralPath $ErrorLogDirectory)) {
            $latestErrorLog = Get-ChildItem -LiteralPath $ErrorLogDirectory -Filter "*.err" -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1

            if ($latestErrorLog) {
                Write-Host ""
                Write-Host "Last lines from MySQL error log: $($latestErrorLog.FullName)"
                Get-Content -LiteralPath $latestErrorLog.FullName -Tail 80 -ErrorAction SilentlyContinue
                Write-Host ""
            }
        }

        throw "Command failed with exit code ${exitCode}: $FilePath $($Arguments -join ' ')"
    }
}

function Invoke-NativeQuiet {
    param(
        [string]$FilePath,
        [string[]]$Arguments
    )

    $stdoutFile = Join-Path ([IO.Path]::GetTempPath()) ("mysql-native-out-" + [guid]::NewGuid().ToString("N") + ".log")
    $stderrFile = Join-Path ([IO.Path]::GetTempPath()) ("mysql-native-err-" + [guid]::NewGuid().ToString("N") + ".log")

    try {
        $process = Start-Process -FilePath $FilePath -ArgumentList $Arguments -Wait -PassThru -NoNewWindow -RedirectStandardOutput $stdoutFile -RedirectStandardError $stderrFile
        return $process.ExitCode
    }
    finally {
        Remove-Item -LiteralPath $stdoutFile -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $stderrFile -Force -ErrorAction SilentlyContinue
    }
}

Assert-Administrator
Install-VisualCRuntimeIfMissing

if (-not (Test-Path -LiteralPath $ZipPath)) {
    throw "MySQL zip package not found: $ZipPath"
}

Write-Warning "This script enables remote root login with password '$RootPassword'. Use it only in a trusted lab/dev network."

$service = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
if ($service) {
    if (-not $Force) {
        throw "Service '$ServiceName' already exists. Re-run with -Force if you want this script to stop and remove it first."
    }

    if ($service.Status -ne "Stopped") {
        Stop-Service -Name $ServiceName -Force
    }
    Invoke-Checked -FilePath "sc.exe" -Arguments @("delete", $ServiceName)
    Start-Sleep -Seconds 2
}

if (Test-Path -LiteralPath $InstallDir) {
    $hasFiles = @(Get-ChildItem -LiteralPath $InstallDir -Force -ErrorAction SilentlyContinue).Count -gt 0
    if ($hasFiles -and -not $Force) {
        throw "Install directory '$InstallDir' is not empty. Re-run with -Force if it is safe to replace."
    }
    if ($hasFiles) {
        Remove-Item -LiteralPath $InstallDir -Recurse -Force
    }
}

New-Item -Path $InstallDir -ItemType Directory -Force | Out-Null

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("mysql-install-" + [guid]::NewGuid().ToString("N"))
New-Item -Path $tempRoot -ItemType Directory -Force | Out-Null

try {
    Write-Host "Extracting $ZipPath ..."
    Expand-Archive -LiteralPath $ZipPath -DestinationPath $tempRoot -Force

    $mysqldSource = Get-ChildItem -Path $tempRoot -Filter "mysqld.exe" -Recurse |
        Where-Object { $_.FullName -match "\\bin\\mysqld\.exe$" } |
        Select-Object -First 1

    if (-not $mysqldSource) {
        throw "Could not find bin\mysqld.exe after extracting the zip package."
    }

    $sourceRoot = Split-Path -Parent (Split-Path -Parent $mysqldSource.FullName)
    Write-Host "Copying MySQL files to $InstallDir ..."
    Copy-Item -Path (Join-Path $sourceRoot "*") -Destination $InstallDir -Recurse -Force
}
finally {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}

$binDir = Join-Path $InstallDir "bin"
$dataDir = Join-Path $InstallDir "data"
$myIni = Join-Path $InstallDir "my.ini"
$mysqld = Join-Path $binDir "mysqld.exe"
$mysql = Join-Path $binDir "mysql.exe"
$mysqladmin = Join-Path $binDir "mysqladmin.exe"

if (-not (Test-Path -LiteralPath $mysqld)) {
    throw "mysqld.exe not found at $mysqld"
}

$baseDirForIni = $InstallDir.Replace("\", "/")
$dataDirForIni = $dataDir.Replace("\", "/")

@"
[mysqld]
basedir=$baseDirForIni
datadir=$dataDirForIni
port=$Port
bind-address=0.0.0.0
character-set-server=utf8mb4

[client]
port=$Port
default-character-set=utf8mb4
"@ | Set-Content -LiteralPath $myIni -Encoding ASCII

Write-Host "Initializing MySQL data directory ..."
New-Item -Path $dataDir -ItemType Directory -Force | Out-Null
Invoke-Checked -FilePath $mysqld -Arguments @("--defaults-file=$myIni", "--initialize-insecure", "--console") -ErrorLogDirectory $dataDir

Write-Host "Installing Windows service '$ServiceName' ..."
Invoke-Checked -FilePath $mysqld -Arguments @("--install", $ServiceName, "--defaults-file=$myIni")

Write-Host "Starting service '$ServiceName' ..."
Start-Service -Name $ServiceName

$ready = $false
for ($i = 0; $i -lt 30; $i++) {
    $pingExitCode = Invoke-NativeQuiet -FilePath $mysqladmin -Arguments @("--protocol=tcp", "-uroot", "--skip-password", "--port=$Port", "ping")
    if ($pingExitCode -eq 0) {
        $ready = $true
        break
    }
    Start-Sleep -Seconds 2
}
if (-not $ready) {
    throw "MySQL service started, but mysqladmin ping did not succeed within 60 seconds."
}

$escapedRootPassword = $RootPassword.Replace("'", "''")
$sql = @(
    "CREATE USER IF NOT EXISTS 'root'@'%' IDENTIFIED BY '$escapedRootPassword'",
    "ALTER USER 'root'@'%' IDENTIFIED BY '$escapedRootPassword'",
    "GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION",
    "ALTER USER 'root'@'localhost' IDENTIFIED BY '$escapedRootPassword'",
    "FLUSH PRIVILEGES"
) -join "; "

Write-Host "Configuring root password and remote root login ..."
Invoke-Checked -FilePath $mysql -Arguments @("--protocol=tcp", "-uroot", "--skip-password", "--port=$Port", "--execute=$sql")

$machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
$pathParts = $machinePath -split ";" | Where-Object { $_ }
if ($pathParts -notcontains $binDir) {
    Write-Host "Adding $binDir to the system Path ..."
    [Environment]::SetEnvironmentVariable("Path", (($pathParts + $binDir) -join ";"), "Machine")
}
$envPathParts = $env:Path -split ";" | Where-Object { $_ }
if ($envPathParts -notcontains $binDir) {
    $env:Path = ($envPathParts + $binDir) -join ";"
}

$ruleName = "MySQL $Port"
if (-not (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue)) {
    Write-Host "Opening Windows Firewall port $Port ..."
    New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Action Allow -Protocol TCP -LocalPort $Port | Out-Null
}

Write-Host ""
Write-Host "MySQL installed successfully."
Write-Host "Install directory : $InstallDir"
Write-Host "Service name      : $ServiceName"
Write-Host "Root password     : $RootPassword"
Write-Host "Remote login      : mysql -h <server-ip> -P $Port -uroot -p"
Write-Host "Local login       : mysql -uroot -p"
