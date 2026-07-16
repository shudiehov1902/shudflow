param(
    [string]$UmamiPath = 'C:\Services\umami',
    [string]$BackupPath = 'C:\Backups\umami',
    [int]$RetentionCount = 14
)

$ErrorActionPreference = 'Stop'
$pgDump = 'C:\Program Files\PostgreSQL\18\bin\pg_dump.exe'
$envFile = Join-Path $UmamiPath '.env'
$databaseUrl = (Get-Content $envFile | Where-Object { $_ -like 'DATABASE_URL=*' } | Select-Object -First 1) -replace '^DATABASE_URL=', ''

if (-not $databaseUrl) {
    throw 'DATABASE_URL is missing from the Umami environment file.'
}

$uri = [Uri]$databaseUrl
$userInfo = $uri.UserInfo.Split(':', 2)
$databaseUser = [Uri]::UnescapeDataString($userInfo[0])
$databasePassword = [Uri]::UnescapeDataString($userInfo[1])
$databaseName = $uri.AbsolutePath.TrimStart('/')
$destination = Join-Path $BackupPath ("umami-{0}.dump" -f (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ'))

New-Item -ItemType Directory -Path $BackupPath -Force | Out-Null
$env:PGPASSWORD = $databasePassword

try {
    & $pgDump `
        --host 127.0.0.1 `
        --port 5432 `
        --username $databaseUser `
        --dbname $databaseName `
        --format custom `
        --clean `
        --if-exists `
        --no-owner `
        --no-privileges `
        --file $destination

    if ($LASTEXITCODE -ne 0) {
        throw "pg_dump failed with exit code $LASTEXITCODE."
    }

    Get-ChildItem $BackupPath -Filter 'umami-*.dump' -File |
        Sort-Object LastWriteTime -Descending |
        Select-Object -Skip $RetentionCount |
        Remove-Item -Force

    Write-Output $destination
}
finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    Remove-Variable databasePassword -ErrorAction SilentlyContinue
}
