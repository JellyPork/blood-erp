#!/bin/sh
# Tests the ERP packages against the PostgreSQL server at $1, such as
# postgres://postgres:testpass@127.0.0.1:55432, in a database that it makes and drops: erp_trial.
# $PSQL is the psql to use.
set -eu
server=$1
psql=${PSQL:-psql}
cd "$(dirname "$0")/.."
bin=$(mktemp -d)
drop() { "$psql" -q "$server/postgres?sslmode=disable" -c "DROP DATABASE IF EXISTS erp_trial" 2>/dev/null; }
trap 'drop; rm -r "$bin"' EXIT
blood build trial.main -o "$bin/trial"
drop
"$psql" -q "$server/postgres?sslmode=disable" -c "CREATE DATABASE erp_trial"
"$bin/trial" "$server/erp_trial?sslmode=disable"

# Four programs want 200 pieces, and there are 150.
url="$server/erp_trial?sslmode=disable"
pids=
for _ in 1 2 3 4; do "$bin/trial" "$url" work 50 & pids="$pids $!"; done
for p in $pids; do wait "$p"; done
left=$("$bin/trial" "$url" left)
echo "$left"
[ "$left" = "0 left, 150 taken, cost 1000.00" ]
