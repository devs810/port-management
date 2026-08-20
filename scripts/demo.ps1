# Seeds the Port Management System with demo data through the API gateway.
# Usage: $env:BASE_URL="http://localhost:8080"; ./scripts/demo.ps1
$ErrorActionPreference = "Stop"

$BASE_URL = if ($env:BASE_URL) { $env:BASE_URL } else { "http://localhost:8080" }
$json = "application/json"

function Invoke-Api {
    param([string]$Method, [string]$Path, [string]$Body = "")
    if ($Body) {
        Invoke-RestMethod -Method $Method -Uri "$BASE_URL$Path" -ContentType $json -Body $Body
    } else {
        Invoke-RestMethod -Method $Method -Uri "$BASE_URL$Path"
    }
}

Write-Host "==> Creating berths"
Invoke-Api POST /api/berths '{"code":"B1","terminal":"Container Terminal A","location":"North Quay","maxDraftMeters":15.0,"maxLengthMeters":400.0}' | Out-Null
Invoke-Api POST /api/berths '{"code":"B2","terminal":"Container Terminal A","location":"North Quay","maxDraftMeters":15.0,"maxLengthMeters":400.0}' | Out-Null
Invoke-Api POST /api/berths '{"code":"B3","terminal":"Bulk Terminal B","location":"South Quay","maxDraftMeters":18.0,"maxLengthMeters":330.0}' | Out-Null
Invoke-Api POST /api/berths '{"code":"B4","terminal":"Liquid Terminal C","location":"East Basin","maxDraftMeters":20.0,"maxLengthMeters":280.0}' | Out-Null

Write-Host "==> Registering vessels"
$v1 = Invoke-Api POST /api/vessels '{"name":"MV Horizon Star","imoNumber":"9712345","type":"CONTAINER","countryOfRegistration":"Singapore","capacityTons":120000}'
$v2 = Invoke-Api POST /api/vessels '{"name":"MV Pacific Dawn","imoNumber":"9876543","type":"BULK_CARRIER","countryOfRegistration":"Panama","capacityTons":90000}'
$v3 = Invoke-Api POST /api/vessels '{"name":"MV Baltic Pride","imoNumber":"9101234","type":"TANKER","countryOfRegistration":"Liberia","capacityTons":150000}'

Write-Host "==> Scheduling arrivals"
Invoke-Api POST "/api/vessels/$($v1.id)/schedule" '{"portCode":"RTM","eta":"2026-08-20T06:00:00Z","etd":"2026-08-21T18:00:00Z"}' | Out-Null
Invoke-Api POST "/api/vessels/$($v2.id)/schedule" '{"portCode":"RTM","eta":"2026-08-21T08:00:00Z","etd":"2026-08-22T12:00:00Z"}' | Out-Null

Write-Host "==> Booking cargo"
$c1 = Invoke-Api POST /api/cargo ("{""vesselId"":$($v1.id),""vesselName"":""MV Horizon Star"",""originPort"":""Singapore"",""destinationPort"":""Rotterdam"",""cargoType"":""Container"",""weightKg"":8000.0}")
$c1_ref = $c1.bookingReference
Invoke-Api POST /api/cargo ("{""vesselId"":$($v2.id),""vesselName"":""MV Pacific Dawn"",""originPort"":""Hamburg"",""destinationPort"":""Singapore"",""cargoType"":""Bulk"",""weightKg"":45000.0}") | Out-Null

Write-Host "==> Arriving vessel (triggers berth auto-allocation via Kafka)"
Invoke-Api POST "/api/vessels/$($v1.id)/arrive" | Out-Null
Start-Sleep -Seconds 3

Write-Host "==> Moving cargo to IN_TRANSIT"
Invoke-Api PATCH "/api/cargo/$c1_ref/status" '{"status":"IN_TRANSIT","location":"at sea"}' | Out-Null

Write-Host "`n==> Vessels"
Invoke-Api GET /api/vessels | Select-Object id, name, status | Format-Table

Write-Host "==> Berth availability"
Invoke-Api GET /api/berths/availability | ConvertTo-Json -Depth 3

Write-Host "`n==> Cargo stats"
Invoke-Api GET /api/cargo/stats | ConvertTo-Json

Write-Host "`n==> Notifications (recent 5)"
Invoke-Api GET /api/notifications | Select-Object -First 5 | Select-Object type, source | Format-Table

Write-Host "==> Port overview"
Invoke-Api GET /api/port/overview | ConvertTo-Json -Depth 4
