$ErrorActionPreference = 'Stop'

$umamiPath = 'C:\Services\umami'
$envPath = Join-Path $umamiPath '.env'
$logPath = Join-Path $umamiPath 'logs'
$node = 'C:\Program Files\nodejs\node.exe'
$nextCli = Join-Path $umamiPath 'node_modules\next\dist\bin\next'
$outLog = Join-Path $logPath 'umami-out.log'
$errorLog = Join-Path $logPath 'umami-error.log'

New-Item -ItemType Directory -Path $logPath -Force | Out-Null

foreach ($log in @($outLog, $errorLog)) {
    if ((Test-Path $log) -and (Get-Item $log).Length -gt 10MB) {
        Move-Item $log "$log.previous" -Force
    }
}

Get-Content $envPath | ForEach-Object {
    if ($_ -match '^\s*([^#][^=]*)=(.*)$') {
        [Environment]::SetEnvironmentVariable($matches[1].Trim(), $matches[2], 'Process')
    }
}

$env:NODE_ENV = 'production'

$process = Start-Process `
    -FilePath $node `
    -ArgumentList "`"$nextCli`" start --hostname 127.0.0.1 --port 3001" `
    -WorkingDirectory $umamiPath `
    -RedirectStandardOutput $outLog `
    -RedirectStandardError $errorLog `
    -WindowStyle Hidden `
    -Wait `
    -PassThru

# Any exit is unexpected; a non-zero result lets Task Scheduler restart the server.
if ($process.ExitCode -eq 0) {
    exit 1
}

exit $process.ExitCode
