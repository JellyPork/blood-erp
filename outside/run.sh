#!/bin/sh
# Builds the example of MODULES.md as a project of its own, which fetches the last commit of this repository
# through Git, and tries it against the PostgreSQL server at $1 in a database that it makes and drops:
# erp_outside. $PSQL is the psql to use, and $PORT a free port.
set -eu
server=$1
psql=${PSQL:-psql}
port=${PORT:-8972}
cd "$(dirname "$0")/.."
repo=$PWD
rev=$(git rev-parse HEAD)
dir=$(mktemp -d)
pid=
drop() { "$psql" -q "$server/postgres?sslmode=disable" -c "DROP DATABASE IF EXISTS erp_outside WITH (FORCE)" 2>/dev/null; }
trap '[ -z "$pid" ] || kill "$pid"; drop; rm -rf "$dir"' EXIT
mkdir "$dir/notes" "$dir/shop"
awk -v dir="$dir" '/^```blood file=/ { sub(/.*file=/, ""); out = dir "/" $0; next } /^```/ { out = "" } out { print > out }' MODULES.md
sed -i "s|ERP_URL|file://$repo|; s|ERP_REV|$rev|" "$dir/notes/package.blood"
web='[.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio]'
cat > "$dir/shop/package.blood" <<END
Package {
    name: "shop"
    entry: "shop.main"
    deps: [
        Dep { name: "erp.web", source: .Git { url: "file://$repo", rev: "$rev", path: "web" }, caps: $web }
        Dep { name: "erp.purchases", source: .Git { url: "file://$repo", rev: "$rev", path: "purchases" }, caps: $web }
        Dep { name: "notes", caps: $web }
        Dep { name: "sql", source: .Blood, caps: [.Clock] }
        Dep { name: "sql.pg", source: .Blood, caps: [.Clock, .Fs, .Net, .Random] }
    ]
}
END
cat > "$dir/workspace.blood" <<END
Workspace {
    members: ["notes", "shop"]
    toolchain: "0.0.26"
    grants: [
    ]
}
END
cd "$dir"
export BLOOD_PKG_ALLOW_LOCAL=1
# Blood lists the access that packages behind other packages need. Read it before you accept it for real.
for _ in 1 2 3 4 5; do
    blood pkg lock > lock.txt 2>&1 || true
    sed -n 's/^ *grants: *\(Grant.*\)/        \1/p' lock.txt > more.txt
    [ -s more.txt ] || break
    sed -i '/^    grants: \[/r more.txt' workspace.blood
done
blood build shop.main -o erp
drop
"$psql" -q "$server/postgres?sslmode=disable" -c "CREATE DATABASE erp_outside"
url="$server/erp_outside?sslmode=disable"
first=$(./erp "$url" setup Shop ana Ana MXN 16 | sed 's/.*: //')
./erp "$url" serve "$port" &
pid=$!
site=http://127.0.0.1:$port
curl -s --retry 20 --retry-connrefused --retry-delay 1 -o /dev/null "$site/sign-in"
get() { curl -s -b jar -c jar "$site$1"; }
post() { t=$(get "$1" | grep -o 'name="ticket" value="[^"]*' | head -1 | sed 's/.*="//'); path=$2; shift 2; curl -s -o /dev/null -b jar -c jar --data-urlencode "ticket=$t" "$@" "$site$path"; }
post /sign-in /sign-in -d login=ana -d "password=$first"
post /account /account/password -d "old=$first" -d "new=a long password" -d "again=a long password"
post /m/notes /m/notes/add -d "text=Call <Acme>"
get /m/notes | grep -q '<li>Call &lt;Acme&gt;</li>'
get / | grep -q 'href="/m/purchases"'
get /roles | grep -q 'notes.write: write notes'
[ "$("$psql" -At "$url" -c "SELECT count(*) FROM erp_history WHERE relation = 'notes_notes' AND user_id = 1")" = 1 ]
echo "a module from outside works"
