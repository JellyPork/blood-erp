# ledger

Double-entry accounting to use inside a [Blood](https://github.com/anomalyco/blood) program. You give it
accounts and entries. It refuses an entry that doesn't balance, and works out balances and reports.

It is experimental and Blood is pre-alpha, so don't keep a company's real books with it. No accountant
has reviewed it.

```blood
let book = ledger.Book.new("MXN")?
book.add_account(ledger.Account { code: "101", name: "Cash", kind: .Asset })?
book.add_account(ledger.Account { code: "208", name: "VAT collected", kind: .Liability })?
book.add_account(ledger.Account { code: "401", name: "Sales", kind: .Income })?

book.post(date, "Invoice 1", [
    ledger.debit("101", decimal.Decimal.parse("1160")?),
    ledger.credit("401", decimal.Decimal.parse("1000")?),
    ledger.credit("208", decimal.Decimal.parse("160")?),
], .Some("INV-1"))?

book.balance("101", date)?    // 1160.00
```

[`example/main.blood`](../example/main.blood) is a complete program. Run it with `blood run example.main`.

## What it does

| To | Use |
|---|---|
| Set up | `Book.new`, `add_currency`, `add_account`, `close_account`, `reopen_account` |
| Record | `post`, `reverse`, `close` |
| Protect a period that was already filed | `lock` |
| Ask for a balance | `balance`, `foreign_balance` |
| Report | `trial_balance`, `statement`, `income`, `balance_sheet` |
| Read entries back | `entry`, `len`, `find` |

- Debits are positive and credits negative in `balance`, `trial_balance` and `statement`. In `income` and
  `balance_sheet`, an amount is positive on the side its account normally has.
- Entries never change. `reverse` undoes one by adding its opposite, once per entry.
- A reference, such as an invoice number, can be used once, so sending the same invoice twice is an error.
- An error leaves the book as it was.
- `close` moves the profit of a period to an equity account. `income` still reports the period afterwards.

## Other currencies

Every line has an amount in the book's currency, and entries balance in that one. A line can also say how
much it was in another currency:

```blood
book.add_currency("USD")?
book.add_account(ledger.Account { code: "102", name: "Dollar account", kind: .Asset, currency: .Some("USD") })?

let dollars = ledger.Foreign { amount: decimal.Decimal.parse("1000")?, currency: "USD" }
book.post(date, "Buy dollars", [
    ledger.debit("102", decimal.Decimal.parse("18000")?, .Some(dollars)),
    ledger.credit("101", decimal.Decimal.parse("18000")?),
])?
```

You choose the exchange rate, and you post the differences when it changes: a line with a foreign amount
of 0 changes what the dollars are worth and not how many there are.

## Save it in PostgreSQL

`ledger.db` is a second package in this repository. A `Store` has the same functions as a `Book`, and
saves each change in one transaction:

```blood
let config = sql.pg.PoolConfig.from_pg(pg.Config.from_url("postgres://user:password@localhost/shop")?)
provide { sql.pg.Open(config) } {
    ledger.db.migrate()?
    let store = ledger.db.create("My shop", "MXN")?    // later: ledger.db.open("My shop")?
    store.add_account(ledger.Account { code: "101", name: "Cash", kind: .Asset })?
    // ...
    store.post(date, "Invoice 1", lines, .Some("INV-1"))?
    store.book().trial_balance(from, to)
}
```

- Several programs can use the same book. Their changes go one after another, and each one checks the
  rules against everything saved so far. Call `refresh` before a report to include what others posted.
- To save something else together with an entry, such as the invoice it comes from, start a transaction
  with `sql.tx_write` and call the store inside `provide { sql.InTx(tx.id()) }`. Both are saved or neither.
- One database can hold many books, for example one per company.
- Triggers refuse to change or delete entries, and to add one that doesn't balance, even from other
  programs. A database administrator can still get around them.
- The tables are plain: `SELECT account, sum(amount) FROM ledger_lines WHERE book = 1 GROUP BY account`
  gives the balances. Debits are positive and credits negative.
- Every open `Store` keeps its whole book in memory, and loads all of it again when another program
  changes an account, a currency or the lock date.
- Blood's PostgreSQL client uses cryptography that nobody has audited yet.

`live/run.sh` tests it against a server. I have only tried PostgreSQL 18.

## Limits

- A `Book` lives in memory. To save it somewhere other than PostgreSQL, store what `entry` gives and put
  it back with `restore`.
- Amounts are never rounded: one with more decimals than its currency is an error. Round first, and use
  `Decimal.allocate` to split a total without losing a cent.
- For each currency, all the amounts in a book can add up to 92,233,720,368,547,758.07 with two decimals.
  Past that, `post` fails with `TooLarge`.
- It has no taxes, invoices, budgets, exchange rates or groups of accounts.

## Speed

`bench/` posts 200,000 entries of two lines to 200 accounts. On my laptop that took about 70 ms, a trial
balance about 1 ms and a balance sheet about 10 ms, with Blood 0.0.26. Run it with
`blood run --release bench.main`.

With PostgreSQL 18 on the same laptop, a post took about 2 ms, and opening a book of 100,000 entries
about 0.2 s. `live/run.sh` measures both.

If you want a program to keep your own accounts in a text file, look at
[blood-money](https://github.com/kamn/blood-money).

MIT, see [LICENSE](../LICENSE).
