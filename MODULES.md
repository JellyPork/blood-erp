# Write a module

A module adds tables, permissions and pages to the ERP from a repository of its own. Nothing here has to
change for it. `purchases/` is a complete one. This page makes a small one, a list of notes for each company.

A program chooses its modules when it is built. There is no way to install one into a running program, and a
module can do anything that the program can: read its code before you add it.

## The package

```blood file=notes/package.blood
Package {
    name: "notes"
    version: "0.1.0"
    caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio]
    deps: [
        Dep { name: "erp", source: .Git { url: "ERP_URL", rev: "ERP_REV", path: "core" }, caps: [.Clock] }
        Dep { name: "erp.web", source: .Git { url: "ERP_URL", rev: "ERP_REV", path: "web" }, caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }
        Dep { name: "html", source: .Blood, caps: [] }
        Dep { name: "sql", source: .Blood, caps: [.Clock] }
    ]
}
```

## The module

```blood file=notes/notes.blood
namespace notes

const READ: str = "notes.read"
const WRITE: str = "notes.write"

const FIRST: str = r#"
CREATE TABLE notes_notes (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    company BIGINT NOT NULL REFERENCES erp_companies,
    text TEXT NOT NULL CHECK (text <> '')
);
SELECT erp_track('notes_notes');
"#

@derive(sql.Row)
struct Note { text: str }

pub layer Module: erp.web.Modules needs { erp.web.Modules, sql.Db } {
    fn all() -> Vec<erp.web.About> {
        let out = erp.web.Modules.all()
        out.push(erp.web.About {
            name: "notes"
            links: [erp.web.Link { permission: READ, path: "/m/notes", name: "Notes" }]
            permissions: [(READ, "read notes"), (WRITE, "write notes")]
            steps: [FIRST]
        })
        out
    }

    fn show(module: str, p: erp.web.Page, at: Vec<str>, form: Vec<(str, str)>) -> (str, html.Html) fails { erp.web.Problem } {
        if module != "notes" { return erp.web.Modules.show(module, p, at, form)? }
        if !erp.web.may(p, READ)? { fail erp.web.Problem { text: "you can't read notes" } }
        let rows: Vec<html.Html> = []
        for n in erp.web.ok(try sql"SELECT text FROM notes_notes WHERE company = ${p.s.company()} ORDER BY id".query_as<Note>())? { rows.push(html"<li>${n.text}</li>") }
        ("Notes", html"<ul>$rows</ul><form method=\"post\" action=\"/m/notes/add\">${erp.web.ticket(p)}<label>Note<input name=\"text\" value=\"${erp.web.field(form, "text")}\" required></label><button>Add</button></form>")
    }

    fn act(module: str, p: erp.web.Page, at: Vec<str>, action: str, form: Vec<(str, str)>) -> erp.web.Done fails { erp.web.Problem } {
        if module != "notes" { return erp.web.Modules.act(module, p, at, action, form)? }
        if action != "add" { fail erp.web.Problem { text: "there is no such action" } }
        add(p.s, erp.web.field(form, "text"))?
        .Go { to: "/m/notes" }
    }
}

/// `begin_as` checks the permission and signs the history.
fn add(s: erp.Session, text: str) needs { sql.Db } fails { erp.web.Problem } {
    let tx = erp.web.ok(try erp.begin_as(s, WRITE, false))?
    let committed = false
    defer { if !committed { erp.undo(tx.id()) } }
    provide { sql.InTx(tx.id()) } {
        let _ = erp.web.ok(try sql"INSERT INTO notes_notes (company, text) VALUES (${s.company()}, $text)".exec())?
    }
    erp.web.ok(try erp.commit_as(tx))?
    committed = true
}
```

## The program

Copy [app/main.blood](app/main.blood) and name the module in `provide`, after `NoModules`:

```blood file=shop/main.blood
namespace shop

pub fn main() -> u8 {
    provide { std.sys.Host } {
        try {
            provide { sql.pg.Open(erp.web.database()?), erp.web.NoModules, erp.purchases.Module, notes.Module } { erp.web.run()? }
            0
        } catch {
            erp.web.Problem { text } => {
                std.sys.Stdio.eprintln(text)
                1
            }
            e => {
                std.sys.Stdio.eprintln("can't open the database: $e")
                1
            }
        }
    }
}
```

The next `serve` creates the tables. The administrator can use the pages at once. For the others, tick the
new permissions in Roles.

## Rules

- Every query names the company, and every action checks a permission. A path is open to whoever is signed
  in, and the ERP doesn't check it for you.
- Every form has `erp.web.ticket(p)`. It posts to the path of its page plus one part, the action. If the
  action fails, the same page shows again with the reason, and `form` has what was written.
- After a release, never change a step in `steps`. Add another one at the end. The ERP refuses to start if
  the text of a step that ran is different.
- Start tables with the name of the module and `_`, and permissions with the name and a dot. Don't change
  the tables of other packages: call their functions, which keep the book right.
- To post to the book, open it with `erp.accounting.open` and pass your own permission to `post`, as
  `purchases/` does. If you hold a row of your own first, always take it before `erp.stock` and the book.
- The pages have no JavaScript, and the headers refuse it.
- These packages will change. Pin a revision.
