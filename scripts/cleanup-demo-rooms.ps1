$ErrorActionPreference = 'Stop'

$environmentPath = Join-Path $PSScriptRoot '..\postman\MindSpark.local.postman_environment.json'
if (-not (Test-Path -LiteralPath $environmentPath)) {
    throw "Postman environment not found: $environmentPath"
}

$environment = Get-Content -LiteralPath $environmentPath -Raw | ConvertFrom-Json
$environmentValues = @{}
foreach ($entry in $environment.values) {
    $environmentValues[$entry.key] = $entry.value
}

$username = $environmentValues['adminUsername']
$password = $environmentValues['adminPassword']
if ([string]::IsNullOrWhiteSpace($username) -or [string]::IsNullOrWhiteSpace($password)) {
    throw 'adminUsername or adminPassword is missing from the Postman environment.'
}

$tokenUrl = 'http://localhost:8180/realms/mindspark/protocol/openid-connect/token'
$gatewayUrl = 'http://localhost:8080'
$form = @{
    grant_type = 'password'
    client_id  = 'postman'
    username   = $username
    password   = $password
}

try {
    $tokenResponse = Invoke-RestMethod `
        -Uri $tokenUrl `
        -Method Post `
        -ContentType 'application/x-www-form-urlencoded' `
        -Body $form
}
catch {
    $statusCode = $null
    if ($_.Exception.Response) {
        $statusCode = [int]$_.Exception.Response.StatusCode
    }
    if ($statusCode) {
        throw "Keycloak token request failed (HTTP $statusCode)."
    }
    throw "Keycloak token request failed ($($_.Exception.GetType().Name))."
}

if ([string]::IsNullOrWhiteSpace($tokenResponse.access_token)) {
    throw 'Keycloak response did not contain an access token.'
}

$headers = @{ Authorization = "Bearer $($tokenResponse.access_token)" }
$targetNames = @(
    'MindSpark Postman demo room',
    'MindSpark Kafka notification demo'
)

try {
    $rooms = Invoke-RestMethod `
        -Uri "$gatewayUrl/api/rooms" `
        -Method Get `
        -Headers $headers
}
catch {
    $statusCode = $null
    if ($_.Exception.Response) {
        $statusCode = [int]$_.Exception.Response.StatusCode
    }
    if ($statusCode) {
        throw "Could not list admin rooms through the Gateway (HTTP $statusCode)."
    }
    throw "Could not list admin rooms through the Gateway ($($_.Exception.GetType().Name))."
}

$deletedCount = 0
$deleteFailures = 0
foreach ($room in @($rooms)) {
    if ($null -eq $room -or [bool]$room.closed -or $targetNames -cnotcontains [string]$room.name) {
        continue
    }

    try {
        Invoke-WebRequest `
            -Uri "$gatewayUrl/api/rooms/$($room.id)" `
            -Method Delete `
            -Headers $headers `
            -UseBasicParsing | Out-Null
        $deletedCount++
    }
    catch {
        $deleteFailures++
        $statusCode = $null
        if ($_.Exception.Response) {
            $statusCode = [int]$_.Exception.Response.StatusCode
        }
        if ($statusCode) {
            Write-Warning "Could not delete matching room $($room.id) (HTTP $statusCode)."
        }
        else {
            Write-Warning "Could not delete matching room $($room.id) ($($_.Exception.GetType().Name))."
        }
    }
}

try {
    $remainingRooms = Invoke-RestMethod `
        -Uri "$gatewayUrl/api/rooms" `
        -Method Get `
        -Headers $headers
}
catch {
    $statusCode = $null
    if ($_.Exception.Response) {
        $statusCode = [int]$_.Exception.Response.StatusCode
    }
    if ($statusCode) {
        throw "Could not verify remaining admin rooms (HTTP $statusCode)."
    }
    throw "Could not verify remaining admin rooms ($($_.Exception.GetType().Name))."
}

$activeRoomCount = @($remainingRooms | Where-Object { -not [bool]$_.closed }).Count
Write-Host "Demo rooms deleted: $deletedCount"
Write-Host "Active rooms remaining for admin: $activeRoomCount"

if ($deleteFailures -gt 0) {
    throw "$deleteFailures matching demo room(s) could not be deleted."
}
