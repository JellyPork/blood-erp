# blood-erp

[![BloodPkg](https://bloodpkg.org/badge/jellypork/blood-erp.svg)](https://bloodpkg.org/pkg/jellypork/blood-erp/)

The start of an open source ERP in [Blood](https://github.com/anomalyco/blood), on PostgreSQL. It has users,
permissions, a history of changes, accounting, contacts, stock, sales and purchases, with a simple web
interface in English. You can use the pages, or call the packages from your own program. Anybody can add a
module from a repository of their own: see [MODULES.md](MODULES.md).

It is experimental, Blood is pre-alpha, and nobody has audited the code. Don't run a company on it.

![An order to a supplier, with the form to record its bill and the list of what was received](docs/order.png)

It needs Blood 0.0.26 and PostgreSQL. I have only tried PostgreSQL 18, on Linux.

| Folder | Package | What it does |
|---|---|---|
| [`ledger/`](ledger/README.md) | `ledger` | Double-entry accounting in memory. It works without the rest |
| `db/` | `ledger.db` | Saves a `ledger` book in PostgreSQL |
| `core/` | `erp` | Companies, users, roles, permissions and history |
| `accounting/` | `erp.accounting` | A book for each company, with permissions |
| `contacts/` | `erp.contacts` | Customers and suppliers |
| `stock/` | `erp.stock` | Products, warehouses and what is in them |
| `sales/` | `erp.sales` | Quotes, orders, deliveries, invoices and payments |
| `web/` | `erp.web` | The pages |
| `purchases/` | `erp.purchases` | A module: orders to suppliers, their bills and payments |
| `app/` | `erp.app` | The program, which chooses the modules |
| `signin/` | `erp.signin` | Passwords and sessions |
| `suite/` | `erp.suite` | Creates the tables of all of them |

```blood
erp.suite.migrate()?
let ana = erp.setup("North", "ana", "Ana")?
ana.add_user("beto", "Beto")?
ana.set_role("Clerk", ["accounting.read", "accounting.post"])?
ana.grant("beto", "Clerk", .Some("North"))?

let book = erp.accounting.create(ana, "MXN")?
// ... add accounts
let beto = erp.enter("beto", "North")?
book.post(beto, date, "Invoice 1", lines, .Some("INV-1"))?    // works
book.close(beto, date, "304", "Close 2026")?                  // fails: needs 'accounting.close'
ana.history("ledger_entries")?                                // Beto posted an entry
```

## Users and permissions

- `erp.enter` asks for no proof. Check who somebody is first, with `erp.signin` as the pages do, or with a
  package such as [blood-oath](https://github.com/baronunread/blood-oath), which has sign-up by email,
  passkeys and a second factor.
- A role is a list of permissions. A user gets a role in one company or in all of them.
- Every action looks the permission up again, so turning a user off works at once.
- `erp.admin` lets a user manage users and roles, and only counts when granted for all companies. The last
  administrator can't be removed.
- These rules hold inside programs that use the packages. Somebody who can write to the database directly
  gets around them.

## History

Triggers write each change to a tracked table in `erp_history`, with the row before and after, the user
and the time. Changes from outside these packages are there too, without a user. Your own tables join with
`SELECT erp_track('my_table')` in a migration.

To save several things together, or none of them, use `act`:

```blood
session.act("sales.invoice", |tx: u64| -> u64 {
    provide { sql.InTx(tx) } {
        // save the invoice, then post its entry with book.post
    }
})?
```

## In the browser

```sh
git clone https://github.com/JellyPork/blood-erp && cd blood-erp
createdb shop
blood build erp.app.main -o erp
./erp postgres://localhost/shop setup "North Shop" ana Ana MXN 16    # currency, and sales tax in percent
./erp postgres://localhost/shop serve 8080
```

`setup` prints a temporary password for `ana`. Open http://127.0.0.1:8080, sign in and choose your own.
Then add other people in Users: each one gets a temporary password, a role and a company. If the only
administrator forgets theirs, run `./erp postgres://localhost/shop password ana` on the server.

The program speaks plain HTTP and only listens on its own machine. For other people, put a proxy with HTTPS
in front, one that keeps the `Host` header, and say where they open it:

```sh
./erp postgres://localhost/shop serve 8080 https://erp.example.com
```

For one person on another computer, a tunnel is enough: `ssh -L 8080:127.0.0.1:8080 the-machine`.

- Passwords have at least 12 characters and are kept as Argon2id hashes. The cryptography of Blood has had no
  audit, and neither has this.
- After 5 wrong passwords, that login has to wait, from 30 seconds up to 15 minutes. So a stranger who
  reaches the page can keep somebody waiting. There is no limit for each computer: the proxy can set one.
- A session ends after 12 hours without use or 7 days, and when the password changes or an administrator
  turns the user off.
- There is no second factor, and no reset by email.
- One request goes at a time, and checking a password takes a moment for everybody.

The pages cover quotes to payments, new contacts and products, receipts of goods and the trial balance.
Stock counts, transfers and changes to quotes need the packages.

## Sales

- A quote becomes an order when it is confirmed, and then it doesn't change.
- An order can be delivered and invoiced in parts, in any order. A line without a product is a service.
- Each line is rounded to the book's currency, and each tax once for each invoice, on the sum of its lines.
- Invoices never change. A credit note takes back a whole invoice, and then the order can be invoiced again.
- A payment belongs to one invoice, and can't be more than it owes. There are no advances.
- Prices are in the book's currency. There are no price lists.
- An invoice here has no value for a tax office. There is no electronic invoicing for any country.

## Purchases

- An order to a supplier is received in parts, into a warehouse. The goods are worth the price of the order.
- The supplier's bill covers what was received and has no bill yet. You type the tax that the paper says.
- If the paper charges another amount for a line, type that. The difference changes the value of the units that
  are still in stock, and the part for those already sold goes to the cost of sales. The order keeps its price,
  so the next receipt of it has the old cost.
- A bill has to cover all that was received of its lines. A bill for only a part, freight and discounts on the
  whole bill have no place yet, unless you spread them over the lines.
- The same bill number of a supplier can't be recorded twice.
- An order can be cancelled while it has nothing received, and can't be changed.
- In the pages, choose its accounts first, under Purchases.

![A supplier's bill that charges 15.00 more than the order](docs/bill.png)

## Stock

```blood
erp.stock.configure(book, ana, erp.stock.Accounts { stock: "115", received: "201", cost: "501", adjustment: "502" })?
erp.stock.add_warehouse(ana, "A", "Main")?
erp.stock.add_product(ana, erp.stock.Product { code: "NAIL", name: "Nail", unit: "piece" })?

erp.stock.receive(mut book, ana, date, "NAIL", "A", ten, hundred)?    // 10 pieces for 100.00
erp.stock.issue(mut book, ana, date, "NAIL", "A", four)?              // 4 of them cost 40.00
```

- Goods are worth their average cost, over all the warehouses of a company. There is no FIFO.
- `receive`, `issue`, `count` and `reverse` post their entry in the same transaction. If the book refuses
  it, for example because the month is locked, the goods don't move either.
- A warehouse can't have less than nothing.
- A move with an earlier date takes the average cost of now, and later moves keep the cost they had.
- Issuing the last piece takes all the value that is left, so no cents stay behind.
- Leave the stock account to this module. Then its balance equals the total of `erp.stock.report`.
- The moves of a company go one after another, so many at once wait for each other.
- There are no lots, serial numbers, expiry dates or other units for the same product.

## Tests

`blood test` needs no server. The scripts need a PostgreSQL server:

```sh
./live/run.sh postgres://user:password@localhost:5432
./trial/run.sh postgres://user:password@localhost:5432
./web/run.sh postgres://user:password@localhost:5432
./outside/run.sh postgres://user:password@localhost:5432    # the last commit, as another project sees it
```

They create databases named `ledger_live`, `ledger_bench`, `erp_trial`, `erp_web_trial` and `erp_outside`, and drop
them, so don't keep anything under those names.

To report a security problem, see [SECURITY.md](SECURITY.md).

MIT, see [LICENSE](LICENSE).
