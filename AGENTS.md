# Working on blood-erp

Blood isn't Rust. Read `blood guide language` and `blood guide traps` before you write any.

| Path | Holds |
|---|---|
| `ledger/ledger.blood` | Public types and errors |
| `ledger/book.blood` | `Book`: accounts, posting, reversing, closing |
| `ledger/report.blood` | Balances and reports |
| `db/schema.blood` | `ledger.db`: the PostgreSQL tables and triggers |
| `db/store.blood` | `ledger.db`: `Store`, a book that is saved |
| `core/` | `erp`: users, roles, permissions and history |
| `accounting/` | `erp.accounting`: a book per company, with permissions |
| `trial/` | Tests `erp` and `erp.accounting` against a real server |
| `live/` | Tests `ledger.db` against a real server |
| `example/` | Example program |
| `bench/` | Times 200,000 entries |

Finish with `blood check && blood lint && blood test && blood test --release --skip-tag property`,
and `live/run.sh postgres://user:password@host:port` if you touched `db/`,
and `trial/run.sh` with the same address if you touched `db/`, `core/` or `accounting/`.

- Rules live in `ledger`, never in `db/`. A `Store` applies each change to its copy first, then saves it.
- Set `Store.stale` as soon as the copy changes, and clear it after the commit.
- Once 0.1.0 is out, never edit a migration. Add a new one.
- Every public function of a module that reads or changes data goes through `erp.begin_as` or
  `Session.act`, and checks that the session is at the right company.
- A new table gets `erp_track`, unless its rows never change and another tracked row names them.
- Amounts are whole cents inside, so nothing is rounded. Decimals only appear at the edges.
- `add_entry` is the only way in. It makes every check before its first change.
- `Currency.volume` bounds every sum. A new kind of posting has to add to it.
- Work out expected numbers by hand. Never copy them from this package's own output.
- `blood test --seeds` leaves out the tests that aren't tagged `property`.
