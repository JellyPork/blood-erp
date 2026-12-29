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
blood build erp.app.main -o "$bin/web"
drop
"$psql" -q "$server/postgres?sslmode=disable" -c "CREATE DATABASE erp_web_trial"
url="$server/erp_web_trial?sslmode=disable"
first=$("$bin/web" "$url" setup "Shop & Co" ana Ana MXN 16 | sed 's/.*: //')
"$bin/web" "$url" serve "$port" &
pid=$!
site=http://127.0.0.1:$port
jar=$bin/ana
# Every request goes as the user of $jar.
curl() { command curl -s -b "$jar" -c "$jar" "$@"; }
touch "$jar"
curl --retry 20 --retry-connrefused --retry-delay 1 -o /dev/null "$site/sign-in"

passed=0
failed=0
# is WHAT GOT WANT
is() {
    if [ "$2" = "$3" ]; then passed=$((passed + 1)); else failed=$((failed + 1)); printf 'FAILED %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fi
}
# has WHAT PATH TEXT
has() { is "$1" "$(curl "$site$2" | grep -cF -- "$3" | sed 's/^[1-9].*/yes/')" yes; }
ticket() { curl "$site$1" | grep -o 'name="ticket" value="[^"]*' | head -1 | sed 's/.*="//'; }
# send PAGE ACTION FIELD=VALUE...: prints the status and where it goes
send() {
    page=$1; action=$2; shift 2
    t=$(ticket "$page")
    for f; do set -- "$@" --data-urlencode "$f"; shift; done
    curl -o "$bin/out" -w '%{http_code} %{redirect_url}' --data-urlencode "ticket=$t" "$@" "$site$action" | sed "s|$site||"
}

code() { curl -o "$bin/out" -w '%{http_code}' "$@"; }

is "nobody yet" "$(curl -o /dev/null -w '%{http_code} %{redirect_url}' "$site/orders/1")" "303 $site/sign-in"
is "a form from nobody" "$(curl -o /dev/null -w '%{http_code} %{redirect_url}' -d x=1 "$site/contacts")" "303 $site/sign-in"
is "wrong password" "$(send /sign-in /sign-in login=ana password=x)" "422 "
is "and why" "$(grep -c 'the user or the password is wrong' "$bin/out")" 1
is "sign in" "$(send /sign-in /sign-in login=ana "password=$first")" "303 /"
is "the cookie" "$(grep -c '^#HttpOnly_127.0.0.1' "$jar")" 1
is "has to change it" "$(curl -o /dev/null -w '%{redirect_url}' "$site/stock")" "$site/account"
is "and can't work" "$(send /account /contacts name=X customer=1)" "303 /account"
is "two different ones" "$(send /account /account/password "old=$first" "new=correct horse battery" again=x)" "422 "
old=$(cat "$jar")
is "change it" "$(send /account /account/password "old=$first" "new=correct horse battery" "again=correct horse battery")" "303 /"
is "another token" "$([ "$old" = "$(cat "$jar")" ] || echo yes)" yes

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
is "pay" "$(curl -o /dev/null -w '%{http_code}' -d "ticket=$t&amount=50&account=102&date=2026-01-08" "$site/invoices/1/pay")" 303
is "pay with a double click" "$(curl -o /dev/null -w '%{http_code}' -d "ticket=$t&amount=50&account=102&date=2026-01-08" "$site/invoices/1/pay")" 422
has "paid once" /invoices/1 "107.76"
is "from another site" "$(code -H 'Origin: https://evil.example' -d "ticket=$(ticket /invoices/1)&amount=1&account=102&date=2026-01-08" "$site/invoices/1/pay")" 403
is "without a ticket" "$(curl -o /dev/null -w '%{http_code}' -d "amount=50&account=102&date=2026-01-08" "$site/invoices/1/pay")" 422
is "with a false ticket" "$(curl -o /dev/null -w '%{http_code}' -d "ticket=31.$(printf '0%.0s' $(seq 64))&amount=50&account=102&date=2026-01-08" "$site/invoices/1/pay")" 422
is "from another name" "$(curl -o /dev/null -w '%{http_code}' -H 'Host: evil.example' "$site/")" 421
is "from a name that looks alike" "$(curl -o /dev/null -w '%{http_code}' -H 'Host: localhost.evil.example' "$site/")" 421
is "take the payment back" "$(send /invoices/1 /invoices/1/unpay payment=1 date=2026-01-09)" "303 /invoices/1"
is "credit" "$(send /invoices/1 /invoices/1/credit date=2026-01-09)" "303 /invoices/1"
is "return" "$(send /orders/1 /orders/1/return move=2 date=2026-01-09)" "303 /orders/1"
has "back in stock" /stock "10 piece"
is "a refused quote" "$(send /orders/new /orders/new customer=1 date=2026-01-05 text1=Painting quantity1=x price1=1 tax1=TAX)" "422 "
is "keeps what was written" "$(grep -c 'value="Painting"' "$bin/out")" 1
is "no such order" "$(curl -o /dev/null -w '%{http_code}' "$site/orders/99")" 404
is "no such page" "$(curl -o /dev/null -w '%{http_code}' "$site/nothing")" 404
has "book" /book "Cost of sales"
is "style" "$(curl -o /dev/null -w '%{http_code} %{content_type}' "$site/style.css")" "200 text/css; charset=utf-8"

# Purchases, a module: its tables, link, permissions and pages.
has "its link" / 'href="/m/purchases"'
is "set up later" "$(code "$site/m/purchases")" 200
is "add an account" "$(send /book /book/account code=503 "name=Rent" kind=Expense)" "303 /book"
is "a false account" "$(send /m/purchases/settings /m/purchases/settings/save payable=999 tax=118)" "422 "
is "accounts for purchases" "$(send /m/purchases/settings /m/purchases/settings/save payable=202 tax=118)" "303 /m/purchases"
send /contacts /contacts name=Acme supplier=1 >/dev/null
is "supplier order" "$(send /m/purchases/new /m/purchases/new/save supplier=2 date=2026-01-10 product1=NAIL quantity1=10 price1=6)" "303 /m/purchases/order/1"
is "a refused one keeps the form" "$(send /m/purchases/new /m/purchases/new/save supplier=2 date=2026-01-10 product1=NAIL quantity1=7.5 price1=6) $(grep -c 'value="7.5"' "$bin/out")" "422  1"
is "receive a part" "$(send /m/purchases/order/1 /m/purchases/order/1/receive q1=4 warehouse=MAIN date=2026-01-11)" "303 /m/purchases/order/1"
has "stock has it" /stock "14 piece"
has "the amount of the order" /m/purchases/order/1 'name="charge1" value="24.00"'
is "a bill from an old page" "$(send /m/purchases/order/1 /m/purchases/order/1/bill charge1=18 count1=3 reference=F-1 tax=3.84 date=2026-01-11 due=2026-02-11)" "422 "
is "a dearer bill" "$(send /m/purchases/order/1 /m/purchases/order/1/bill charge1=26 count1=4 reference=F-0 tax=4.16 date=2026-01-11 due=2026-02-11)" "303 /m/purchases/bill/1"
has "shows the difference" /m/purchases/bill/1 '<td class="n">2.00</td>'
is "goes back" "$(send /m/purchases/bill/1 /m/purchases/bill/1/void date=2026-01-11)" "303 /m/purchases/bill/1"
is "supplier bill" "$(send /m/purchases/order/1 /m/purchases/order/1/bill charge1=24 count1=4 reference=F-1 tax=3.84 date=2026-01-11 due=2026-02-11)" "303 /m/purchases/bill/2"
is "pay it" "$(send /m/purchases/bill/2 /m/purchases/bill/2/pay amount=27.84 account=102 date=2026-01-12)" "303 /m/purchases/bill/2"
is "take the payment back" "$(send /m/purchases/bill/2 /m/purchases/bill/2/unpay payment=1 date=2026-01-12)" "303 /m/purchases/bill/2"
is "take the bill back" "$(send /m/purchases/bill/2 /m/purchases/bill/2/void date=2026-01-12)" "303 /m/purchases/bill/2"
is "send the goods back" "$(send /m/purchases/order/1 /m/purchases/order/1/back receipt=4 date=2026-01-12)" "303 /m/purchases/order/1"
has "stock is as before" /stock "10 piece"
is "no such module" "$(code "$site/m/nothing") $(send /m/purchases/new /m/nothing/save x=1)" "404 422 "
has "its permissions" /roles 'purchases.pay: pay suppliers'
is "a role" "$(send /roles /roles/save name=Buyer may=purchases.read may=purchases.order)" "303 /roles"
has "is saved" /users "purchases.order, purchases.read"
is "not the administrator's" "$(send /roles /roles/save name=Administrator may=sales.read) $(grep -c "the role .*Administrator.* can.*t change" "$bin/out")" "422  1"

# A seller who starts with a temporary password.
is "add a user" "$(send /users /users/add login=beto name=Beto role=Seller "company=Shop & Co")" "200 "
beto=$(grep -o 'class="secret">[^<]*' "$bin/out" | sed 's/.*>//')
is "add the same user" "$(send /users /users/add login=beto name=Beto role=Seller "company=Shop & Co")" "422 "
is "add one with a false role" "$(send /users /users/add login=caro name=Caro role=Boss "company=Shop & Co")" "422 "
is "which adds nobody" "$(curl "$site/users" | grep -c '<td>caro</td>')" 0
hers=$(ticket /contacts)
jar=$bin/beto; touch "$jar"
is "the seller signs in" "$(send /sign-in /sign-in login=beto "password=$beto")" "303 /"
is "changes the password" "$(send /account /account/password "old=$beto" "new=another long password" "again=another long password")" "303 /"
is "sees the orders" "$(code "$site/")" 200
is "but no book" "$(code "$site/book")" 404
is "nor its link" "$(curl "$site/" | grep -c 'href="/book"')" 0
is "nor purchases" "$(code "$site/m/purchases") $(send /account /m/purchases/new/save supplier=2 date=2026-01-10 product1=NAIL quantity1=1 price1=1)" "404 422 "
is "nor roles" "$(code "$site/roles") $(send /account /roles/save name=Seller may=erp.admin)" "404 422 "
is "nor users" "$(code "$site/users")" 404
is "nor a button to invoice" "$(curl "$site/orders/1" | grep -c '/orders/1/invoice')" 0
is "and can't invoice" "$(send /account /orders/1/invoice q2=1 date=2026-01-10 due=2026-01-10)" "422 "
is "for this reason" "$(grep -o 'you need the permission [^<]*' "$bin/out" | sed "s/&#[0-9a-zA-Z]*;\|&apos;/'/g")" "you need the permission 'sales.invoice'"
is "nor add users" "$(send /account /users/add login=x name=X role=Administrator company=)" "422 "
is "nor become administrator" "$(send /account /users/grant login=beto role=Administrator company=)" "422 "
is "nor use a form of somebody else" "$(code -d "ticket=$hers&name=Y&customer=1" "$site/contacts")" 422
is "adds a contact" "$(send /contacts /contacts name=Nuevo customer=1)" "303 /contacts"

jar=$bin/ana
is "turn the seller off" "$(send /users /users/off login=beto)" "303 /users"
is "not herself" "$(send /users /users/off login=ana)" "422 "
jar=$bin/beto
is "who is out at once" "$(curl -o /dev/null -w '%{redirect_url}' "$site/")" "$site/sign-in"
jar=$bin/ana
cp "$jar" "$bin/stolen"
is "sign out" "$(send /account /sign-out)" "303 /sign-in"
jar=$bin/stolen
is "the old cookie is dead" "$(curl -o /dev/null -w '%{redirect_url}' "$site/")" "$site/sign-in"
again=$("$bin/web" "$url" password ana | sed 's/.*: //')
is "a new password from the server" "$(send /sign-in /sign-in login=ana "password=$again")" "303 /"

jar=$bin/stolen
# A storekeeper receives goods, without any permission of accounting.
is "ana changes it too" "$(send /account /account/password "old=$again" "new=correct horse battery" "again=correct horse battery")" "303 /"
is "add a storekeeper" "$(send /users /users/add login=dora name=Dora role=Storekeeper "company=Shop & Co")" "200 "
dora=$(grep -o 'class="secret">[^<]*' "$bin/out" | sed 's/.*>//')
jar=$bin/dora; touch "$jar"
send /sign-in /sign-in login=dora "password=$dora" >/dev/null
send /account /account/password "old=$dora" "new=a long password too" "again=a long password too" >/dev/null
is "the storekeeper receives" "$(send /stock /stock/receive product=NAIL warehouse=MAIN quantity=1 cost=5 date=2026-01-10)" "303 /stock"
has "one more" /stock "11 piece"
again="correct horse battery"

# Behind a proxy with HTTPS.
kill "$pid"; wait "$pid" 2>/dev/null || true
"$bin/web" "$url" serve "$port" https://erp.example.com &
pid=$!
command curl -s --retry 20 --retry-connrefused --retry-delay 1 -o /dev/null "$site/"
is "its own name only" "$(code "$site/sign-in") $(code -H 'Host: erp.example.com' "$site/sign-in")" "421 200"
t=$(grep -o 'name="ticket" value="[^"]*' "$bin/out" | sed 's/.*="//')
cookie=$(command curl -s -D - -o /dev/null -H 'Host: erp.example.com' -H 'Origin: https://erp.example.com' -d "ticket=$t&login=ana" --data-urlencode "password=$again" "$site/sign-in" | grep -i '^set-cookie')
is "a cookie for HTTPS" "$(echo "$cookie" | grep -c '__Host-erp=[0-9a-f]\{64\}; Path=/;.*SameSite=Lax; Secure; HttpOnly')" 1
echo "$passed passed, $failed failed"
[ "$failed" = 0 ]
