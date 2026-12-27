$ErrorActionPreference = 'Stop'

$collection = Join-Path $PSScriptRoot 'MindSpark.postman_collection.json'
$environment = Join-Path $PSScriptRoot 'MindSpark.local.postman_environment.json'
$temporaryEnvironment = Join-Path ([System.IO.Path]::GetTempPath()) ("mindspark-postman-input-{0}.json" -f [guid]::NewGuid().ToString('N'))
$exportedEnvironment = Join-Path ([System.IO.Path]::GetTempPath()) ("mindspark-postman-output-{0}.json" -f [guid]::NewGuid().ToString('N'))

if (-not (Test-Path $collection)) {
    throw "Postman collection not found: $collection"
}
if (-not (Test-Path $environment)) {
    throw "Postman environment not found: $environment"
}

$environmentDocument = Get-Content -LiteralPath $environment -Raw | ConvertFrom-Json
$roomIdVariable = $environmentDocument.values | Where-Object key -eq 'roomId' | Select-Object -First 1
if ($roomIdVariable) {
    $roomIdVariable.value = ''
}
$environmentJson = ConvertTo-Json -InputObject $environmentDocument -Depth 100
[System.IO.File]::WriteAllText($temporaryEnvironment, $environmentJson, (New-Object System.Text.UTF8Encoding($false)))

$folders = @(
    '00 Auth',
    '01 Spring REST',
    '02 Non-Spring REST',
    '03 Eureka',
    '04 Config server',
    '05 API Gateway',
    '06 Circuit Breaker',
    '07 Synchronous communication',
    '08 Kafka asynchronous communication',
    '10 Observability',
    '11 Keycloak',
    '12 OAuth2 Security',
    '13 Deployment and secured end-to-end'
)

Write-Host 'Running MindSpark demo collection without the Polar folder...'
$newmanArgs = @(
    '--yes',
    'newman',
    'run',
    $collection,
    '--environment',
    $temporaryEnvironment,
    '--export-environment',
    $exportedEnvironment,
    '--reporters',
    'cli'
)
foreach ($folder in $folders) {
    $newmanArgs += @('--folder', $folder)
}

Push-Location $PSScriptRoot
try {
    $previousErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & npx @newmanArgs
    $exitCode = $LASTEXITCODE
    $ErrorActionPreference = $previousErrorActionPreference

    if (Test-Path -LiteralPath $exportedEnvironment) {
        $runtimeEnvironment = Get-Content -LiteralPath $exportedEnvironment -Raw | ConvertFrom-Json
        $runtimeValues = @{}
        foreach ($value in $runtimeEnvironment.values) {
            $runtimeValues[$value.key] = $value.value
        }

        $roomId = $runtimeValues['roomId']
        $baseUrl = $runtimeValues['baseUrl']
        $adminToken = $runtimeValues['adminToken']
        if ($roomId -and $baseUrl -and $adminToken) {
            try {
                $cleanupResponse = Invoke-WebRequest `
                    -Uri "$baseUrl/api/rooms/$roomId" `
                    -Method Delete `
                    -Headers @{ Authorization = "Bearer $adminToken" } `
                    -UseBasicParsing `
                    -TimeoutSec 30
                if ($cleanupResponse.StatusCode -in @(200, 204)) {
                    Write-Host "Cleanup: demo room deleted (HTTP $($cleanupResponse.StatusCode))."
                }
                else {
                    Write-Host "FAIL: Demo room cleanup returned HTTP $($cleanupResponse.StatusCode)."
                    $exitCode = 1
                }
            }
            catch {
                $statusCode = $null
                if ($_.Exception.Response) {
                    $statusCode = [int]$_.Exception.Response.StatusCode
                }
                if ($statusCode) {
                    Write-Host "FAIL: Demo room cleanup failed (HTTP $statusCode)."
                }
                else {
                    Write-Host 'FAIL: Demo room cleanup request failed.'
                }
                $exitCode = 1
            }
        }
        elseif ($exitCode -eq 0) {
            Write-Host 'FAIL: Newman passed but the created demo room could not be identified for cleanup.'
            $exitCode = 1
        }
    }
}
finally {
    $ErrorActionPreference = $previousErrorActionPreference
    Pop-Location
    foreach ($temporaryFile in @($temporaryEnvironment, $exportedEnvironment)) {
        if (Test-Path -LiteralPath $temporaryFile) {
            Remove-Item -LiteralPath $temporaryFile -Force
        }
    }
}

if ($exitCode -eq 0) {
    Write-Host 'PASS: Demo Newman completed with no failed requests or assertions.'
}
else {
    Write-Host "FAIL: Demo Newman exited with code $exitCode."
}

exit $exitCode
