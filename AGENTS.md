# Working on ledger

Blood isn't Rust. Read `blood guide language` and `blood guide traps` before you write any.

| Path | Holds |
|---|---|
| `ledger/ledger.blood` | Public types and errors |
| `ledger/book.blood` | `Book`: accounts, posting, reversing, closing |
| `ledger/report.blood` | Balances and reports |
| `example/` | Example program |
| `bench/` | Times 200,000 entries |

Finish with `blood check && blood lint && blood test && blood test --release --skip-tag property`.

- Amounts are whole cents inside, so nothing is rounded. Decimals only appear at the edges.
- `add_entry` is the only way in. It makes every check before its first change.
- `Currency.volume` bounds every sum. A new kind of posting has to add to it.
- Work out expected numbers by hand. Never copy them from this package's own output.
- `blood test --seeds` leaves out the tests that aren't tagged `property`.
