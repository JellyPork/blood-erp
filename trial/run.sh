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
