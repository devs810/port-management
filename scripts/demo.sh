#!/usr/bin/env bash
# Seeds the Port Management System with demo data through the API gateway.
# Usage: BASE_URL=http://localhost:8080 ./scripts/demo.sh
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8080}"

req() { # method path json
  local method="$1" path="$2" body="${3:-}"
  if [ -n "$body" ]; then
    curl -sf -X "$method" "$BASE_URL$path" \
      -H 'Content-Type: application/json' -d "$body"
  else
    curl -sf -X "$method" "$BASE_URL$path"
  fi
}

echo "==> Creating berths"
req POST /api/berths '{"code":"B1","terminal":"Container Terminal A","location":"North Quay","maxDraftMeters":15.0,"maxLengthMeters":400.0}' > /dev/null
req POST /api/berths '{"code":"B2","terminal":"Container Terminal A","location":"North Quay","maxDraftMeters":15.0,"maxLengthMeters":400.0}' > /dev/null
req POST /api/berths '{"code":"B3","terminal":"Bulk Terminal B","location":"South Quay","maxDraftMeters":18.0,"maxLengthMeters":330.0}' > /dev/null
req POST /api/berths '{"code":"B4","terminal":"Liquid Terminal C","location":"East Basin","maxDraftMeters":20.0,"maxLengthMeters":280.0}' > /dev/null

echo "==> Registering vessels"
v1=$(req POST /api/vessels '{"name":"MV Horizon Star","imoNumber":"9712345","type":"CONTAINER","countryOfRegistration":"Singapore","capacityTons":120000}')
v2=$(req POST /api/vessels '{"name":"MV Pacific Dawn","imoNumber":"9876543","type":"BULK_CARRIER","countryOfRegistration":"Panama","capacityTons":90000}')
v3=$(req POST /api/vessels '{"name":"MV Baltic Pride","imoNumber":"9101234","type":"TANKER","countryOfRegistration":"Liberia","capacityTons":150000}')
v1_id=$(echo "$v1" | jq -r .id)
v2_id=$(echo "$v2" | jq -r .id)
v3_id=$(echo "$v3" | jq -r .id)

echo "==> Scheduling arrivals"
req POST "/api/vessels/$v1_id/schedule" '{"portCode":"RTM","eta":"2026-08-20T06:00:00Z","etd":"2026-08-21T18:00:00Z"}' > /dev/null
req POST "/api/vessels/$v2_id/schedule" '{"portCode":"RTM","eta":"2026-08-21T08:00:00Z","etd":"2026-08-22T12:00:00Z"}' > /dev/null

echo "==> Booking cargo"
c1=$(req POST /api/cargo "{\"vesselId\":$v1_id,\"vesselName\":\"MV Horizon Star\",\"originPort\":\"Singapore\",\"destinationPort\":\"Rotterdam\",\"cargoType\":\"Container\",\"weightKg\":8000.0}")
c1_ref=$(echo "$c1" | jq -r .bookingReference)
req POST /api/cargo "{\"vesselId\":$v2_id,\"vesselName\":\"MV Pacific Dawn\",\"originPort\":\"Hamburg\",\"destinationPort\":\"Singapore\",\"cargoType\":\"Bulk\",\"weightKg\":45000.0}" > /dev/null

echo "==> Arriving vessel (triggers berth auto-allocation via Kafka)"
req POST "/api/vessels/$v1_id/arrive" > /dev/null
sleep 3

echo "==> Moving cargo to IN_TRANSIT"
req PATCH "/api/cargo/$c1_ref/status" '{"status":"IN_TRANSIT","location":"at sea"}' > /dev/null

echo "==> Summary"
echo
echo "Vessels:"
req GET /api/vessels | jq -c '.[] | {id, name, status}'
echo
echo "Berth availability:"
req GET /api/berths/availability | jq -c .
echo
echo "Active allocations:"
req GET /api/berths/allocations | jq -c '.[] | {berthCode, vesselName, status}'
echo
echo "Cargo stats:"
req GET /api/cargo/stats | jq -c .
echo
echo "Notifications (recent 5):"
req GET /api/notifications | jq -c '.[0:5] | .[] | {type, source}'
echo
echo "Port overview:"
req GET /api/port/overview | jq -c .
