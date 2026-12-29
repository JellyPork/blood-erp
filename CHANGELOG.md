# Changelog

## 0.1.0 (2026-12-29)

First version, for Blood 0.0.26.

- `ledger`: accounts, balanced entries, reversals, amounts in other currencies, a lock date, year closing,
  trial balance, account statements, income and balance sheet. `ledger.db` keeps books in PostgreSQL.
- `erp`: companies, users, roles, permissions and a history of changes. `erp.accounting` gives each company
  a book.
- `erp.contacts`, and `erp.stock` with products and warehouses at average cost.
- `erp.sales`, from quote to payment.
- `erp.web` shows it in a browser, and `erp.signin` has passwords and sessions.
- Modules can add tables, permissions and pages from another repository. `erp.purchases` is the first one. A
  supplier's bill can charge other amounts than the order.
