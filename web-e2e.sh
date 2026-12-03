#!/usr/bin/env bash
# Start the app and MySQL, add two people (one name is an injection attempt), then check the page and the table itself.
set -euo pipefail
export DB_PASSWORD=throwaway-$RANDOM$RANDOM
docker compose up --build -d >/dev/null 2>&1
trap 'docker compose down -v >/dev/null 2>&1' EXIT
APP=http://localhost:8088/
for _ in $(seq 90); do curl -fs "$APP" | grep -q 'Team directory' && break; sleep 2; done
add() { curl -s -o /dev/null -w '%{http_code}' -X POST "$APP" --data-urlencode "full_name=$1" --data-urlencode "city=$2"; }
fails=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; fails=$((fails + 1)); fi; }

check "adding Grace Hopper answers 303 (redirect after post)" '[ "$(add "Grace Hopper" "Arlington")" = 303 ]'
check "an injection attempt is accepted as an ordinary name" "[ \"\$(add \"x'); DROP TABLE people; --\" 'Nowhere')\" = 303 ]"
check "an empty city is refused with a message" '[ "$(curl -s -X POST "$APP" -d "full_name=No+City&city=" | grep -c "Both fields are needed")" = 1 ]'
page=$(curl -s "$APP")
check "Grace Hopper is listed" 'grep -q "<td>Grace Hopper</td><td>Arlington</td>" <<<"$page"'
check "the injection text is shown escaped, not run" 'grep -q "x&#039;); DROP TABLE people; --" <<<"$page"'
check "the page counts 2 people" 'grep -q "<p>2 people.</p>" <<<"$page"'
rows=$(docker compose exec -T db sh -c 'mysql -N -uadmin -p"$MYSQL_PASSWORD" sample -e "SELECT COUNT(*) FROM people"' 2>/dev/null | tr -d '\r')
check "MySQL itself holds exactly 2 rows" '[ "$rows" = 2 ]'
[ "$fails" = 0 ] && echo "WEB E2E PASSED" || { echo "WEB E2E FAILED ($fails)"; exit 1; }
