#!/bin/sh
# Tests ledger.db against the PostgreSQL server at $1, such as
# postgres://postgres:testpass@127.0.0.1:55432, in databases that it makes and drops: ledger_live and
# ledger_bench. $PSQL is the psql to use.
set -eu
server=$1
psql=${PSQL:-psql}
cd "$(dirname "$0")/.."
bin=$(mktemp -d)
drop() { "$psql" -q "$server/postgres?sslmode=disable" -c "DROP DATABASE IF EXISTS ledger_live" -c "DROP DATABASE IF EXISTS ledger_bench" 2>/dev/null; }
trap 'drop; rm -r "$bin"' EXIT
blood build live.main -o "$bin/live"
drop
"$psql" -q "$server/postgres?sslmode=disable" -c "CREATE DATABASE ledger_live" -c "CREATE DATABASE ledger_bench"
url="$server/ledger_live?sslmode=disable"

"$bin/live" "$url"

# Four programs post to the same book at once.
pids=
for _ in 1 2 3 4; do "$bin/live" "$url" work busy 100 & pids="$pids $!"; done
for p in $pids; do wait "$p"; done
"$bin/live" "$url" count busy "400 500.00"

"$bin/live" "$server/ledger_bench?sslmode=disable" bench "${ENTRIES:-100000}"
