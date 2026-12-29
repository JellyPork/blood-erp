#!/bin/sh
# Tests the web pages with curl against the PostgreSQL server at $1, in a database that it makes and
# drops: erp_web_trial. $PSQL is the psql to use, and $PORT a free port.
set -eu
server=$1
psql=${PSQL:-psql}
port=${PORT:-8971}
cd "$(dirname "$0")/.."
bin=$(mktemp -d)
pid=
drop() { "$psql" -q "$server/postgres?sslmode=disable" -c "DROP DATABASE IF EXISTS erp_web_trial WITH (FORCE)" 2>/dev/null; }
trap '[ -z "$pid" ] || kill "$pid"; drop; rm -r "$bin"' EXIT
blood build erp.web.main -o "$bin/web"
drop
"$psql" -q "$server/postgres?sslmode=disable" -c "CREATE DATABASE erp_web_trial"
url="$server/erp_web_trial?sslmode=disable"
"$bin/web" "$url" setup "Shop & Co" ana Ana MXN 16
"$bin/web" "$url" ana "Shop & Co" "$port" &
pid=$!
site=http://127.0.0.1:$port
curl -s --retry 20 --retry-connrefused --retry-delay 1 -o "$bin/first" "$site/"

passed=0
failed=0
# is WHAT GOT WANT
is() {
    if [ "$2" = "$3" ]; then passed=$((passed + 1)); else failed=$((failed + 1)); printf 'FAILED %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fi
}
# has WHAT PATH TEXT
has() { is "$1" "$(curl -s "$site$2" | grep -cF -- "$3" | sed 's/^[1-9].*/yes/')" yes; }
ticket() { curl -s "$site$1" | grep -o 'name="ticket" value="[^"]*' | head -1 | sed 's/.*="//'; }
# send PAGE ACTION FIELD=VALUE...: prints the status and where it goes
send() {
    page=$1; action=$2; shift 2
    t=$(ticket "$page")
    for f; do set -- "$@" --data-urlencode "$f"; shift; done
    curl -s -o "$bin/out" -w '%{http_code} %{redirect_url}' --data-urlencode "ticket=$t" "$@" "$site$action" | sed "s|$site||"
}

is "add a product" "$(send /stock /stock/product code=NAIL "name=Nail <b>" unit=piece places=0)" "303 /stock"
is "receive" "$(send /stock /stock/receive product=NAIL warehouse=MAIN quantity=10 cost=50 date=2026-01-01)" "303 /stock"
is "add a contact" "$(send /contacts /contacts "name=López <script>" customer=1)" "303 /contacts"
has "text is escaped" /contacts "López &lt;script&gt;"
has "customers to choose" /orders/new '<option value="1">López &lt;script&gt;</option>'
has "products to choose" /orders/new '<option value="NAIL">'
has "taxes to choose" /orders/new '<option value="TAX">'
has "warehouses to choose" /stock '<option value="MAIN">'
is "quote" "$(send /orders/new /orders/new customer=1 date=2026-01-05 product1=NAIL text1= quantity1=4 price1=10 discount1=10 tax1=TAX product2= text2=Service quantity2=1 price2=100 tax2=TAX)" "303 /orders/1"
has "its total" /orders/1 "157.76"
is "confirm" "$(send /orders/1 /orders/1/confirm)" "303 /orders/1"
is "too many" "$(send /orders/1 /orders/1/deliver q1=5 warehouse=MAIN date=2026-01-06)" "422 "
is "and why" "$(grep -c 'line 1: only 4 left' "$bin/out")" 1
is "nothing chosen" "$(send /orders/1 /orders/1/deliver q1=0 warehouse=MAIN date=2026-01-06)" "422 "
is "deliver" "$(send /orders/1 /orders/1/deliver q1=4 warehouse=MAIN date=2026-01-06)" "303 /orders/1"
has "left in stock" /stock "6 piece"
is "invoice" "$(send /orders/1 /orders/1/invoice q1=4 q2=1 date=2026-01-06 due=2026-01-07)" "303 /invoices/1"
has "late" /invoices "days late"
t=$(ticket /invoices/1)
is "pay" "$(curl -s -o /dev/null -w '%{http_code}' -d "ticket=$t&amount=50&account=102&date=2026-01-08" "$site/invoices/1/pay")" 303
is "pay with a double click" "$(curl -s -o /dev/null -w '%{http_code}' -d "ticket=$t&amount=50&account=102&date=2026-01-08" "$site/invoices/1/pay")" 422
has "paid once" /invoices/1 "107.76"
is "without a ticket" "$(curl -s -o /dev/null -w '%{http_code}' -d "amount=50&account=102&date=2026-01-08" "$site/invoices/1/pay")" 422
is "with a false ticket" "$(curl -s -o /dev/null -w '%{http_code}' -d "ticket=31.$(printf '0%.0s' $(seq 64))&amount=50&account=102&date=2026-01-08" "$site/invoices/1/pay")" 422
is "from another name" "$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: evil.example' "$site/")" 421
is "from a name that looks alike" "$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: localhost.evil.example' "$site/")" 421
is "take the payment back" "$(send /invoices/1 /invoices/1/unpay payment=1 date=2026-01-09)" "303 /invoices/1"
is "credit" "$(send /invoices/1 /invoices/1/credit date=2026-01-09)" "303 /invoices/1"
is "return" "$(send /orders/1 /orders/1/return move=2 date=2026-01-09)" "303 /orders/1"
has "back in stock" /stock "10 piece"
is "a refused quote" "$(send /orders/new /orders/new customer=1 date=2026-01-05 text1=Painting quantity1=x price1=1 tax1=TAX)" "422 "
is "keeps what was written" "$(grep -c 'value="Painting"' "$bin/out")" 1
is "no such order" "$(curl -s -o /dev/null -w '%{http_code}' "$site/orders/99")" 404
is "no such page" "$(curl -s -o /dev/null -w '%{http_code}' "$site/nothing")" 404
has "book" /book "Cost of sales"
is "style" "$(curl -s -o /dev/null -w '%{http_code} %{content_type}' "$site/style.css")" "200 text/css; charset=utf-8"
echo "$passed passed, $failed failed"
[ "$failed" = 0 ]
