param(
    [Parameter(Mandatory = $true)]
    [string]$BackupFile,
    [string]$UmamiPath = 'C:\Services\umami'
)

$ErrorActionPreference = 'Stop'
$postgresBin = 'C:\Program Files\PostgreSQL\18\bin'
$envFile = Join-Path $UmamiPath '.env'
$databaseUrl = (Get-Content $envFile | Where-Object { $_ -like 'DATABASE_URL=*' } | Select-Object -First 1) -replace '^DATABASE_URL=', ''
$uri = [Uri]$databaseUrl
$userInfo = $uri.UserInfo.Split(':', 2)
$umamiUser = [Uri]::UnescapeDataString($userInfo[0])
$umamiPassword = [Uri]::UnescapeDataString($userInfo[1])
$testDatabase = 'umami_restore_test'

if (-not (Test-Path $BackupFile)) {
    throw "Backup file not found: $BackupFile"
}

$securePassword = Read-Host 'Enter the local postgres administrator password' -AsSecureString
$passwordPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)

try {
    $postgresPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($passwordPointer)
    $env:PGPASSWORD = $postgresPassword

    & "$postgresBin\dropdb.exe" --host 127.0.0.1 --username postgres --if-exists $testDatabase
    & "$postgresBin\createdb.exe" --host 127.0.0.1 --username postgres --owner $umamiUser $testDatabase
    if ($LASTEXITCODE -ne 0) { throw 'Unable to create the isolated restore-test database.' }

    $env:PGPASSWORD = $umamiPassword
    & "$postgresBin\pg_restore.exe" `
        --host 127.0.0.1 `
        --username $umamiUser `
        --dbname $testDatabase `
        --no-owner `
        --no-privileges `
        --exit-on-error `
        $BackupFile
    if ($LASTEXITCODE -ne 0) { throw 'The backup could not be restored.' }

    $tableCount = & "$postgresBin\psql.exe" `
        --host 127.0.0.1 `
        --username $umamiUser `
        --dbname $testDatabase `
        --tuples-only `
        --no-align `
        --command "select count(*) from pg_tables where schemaname = 'public';"

    if ([int]$tableCount -lt 1) { throw 'Restore test failed: no public tables were restored.' }
    Write-Output "Restore test passed: $tableCount public tables restored."
}
finally {
    if ($postgresPassword) {
        $env:PGPASSWORD = $postgresPassword
        & "$postgresBin\dropdb.exe" --host 127.0.0.1 --username postgres --if-exists $testDatabase | Out-Null
    }
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    Remove-Variable postgresPassword,umamiPassword,securePassword -ErrorAction SilentlyContinue
    if ($passwordPointer -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($passwordPointer)
    }
}
