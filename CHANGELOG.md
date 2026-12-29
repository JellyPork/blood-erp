# Changelog

## 0.1.0 (unreleased)

First version: accounts, balanced entries, reversals, amounts in other currencies, a lock date, year
closing, trial balance, account statements, income and balance sheet. `ledger.db` keeps books in
PostgreSQL. `erp` has companies, users, roles, permissions and a history of changes, and
`erp.accounting` gives each company a book. `erp.contacts` has customers and
suppliers, and `erp.stock` has products and warehouses at average cost. `erp.sales`
goes from quote to payment, and `erp.web` shows it all in a browser. `erp.signin`
has passwords and sessions. Modules can
add tables, permissions and pages from another repository, and `erp.purchases` is the first one. A supplier's bill can charge other
amounts than the order.
