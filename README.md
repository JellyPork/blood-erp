# blood-erp

The start of an open source ERP in [Blood](https://github.com/anomalyco/blood), on PostgreSQL. So far it has
users, permissions, a history of changes and accounting. There are no screens yet: these are packages to
call from a program.

It is experimental, Blood is pre-alpha, and nobody has audited the code. Don't run a company on it.

| Folder | Package | What it does |
|---|---|---|
| [`ledger/`](ledger/README.md) | `ledger` | Double-entry accounting in memory. It works without the rest |
| `db/` | `ledger.db` | Saves a `ledger` book in PostgreSQL |
| `core/` | `erp` | Companies, users, roles, permissions and history |
| `accounting/` | `erp.accounting` | A book for each company, with permissions |

```blood
sql.migrate(erp.accounting.migrations())?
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

- `erp` doesn't sign people in. Check the password yourself, or with a package such as
  [blood-oath](https://github.com/baronunread/blood-oath), and then call `erp.enter` with the login. It
  asks for no proof.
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

## Tests

`blood test` needs no server. `live/run.sh` and `trial/run.sh` need a PostgreSQL server, and I have only
tried version 18:

```sh
./live/run.sh postgres://user:password@localhost:5432
./trial/run.sh postgres://user:password@localhost:5432
```

They create databases named `ledger_live`, `ledger_bench` and `erp_trial`, and drop them.

MIT, see [LICENSE](LICENSE).
