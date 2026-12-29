# Security

This is experimental and nobody has audited it. Passwords, sessions and the connection to PostgreSQL use
Blood's own cryptography, which nobody has audited either. These count as security problems:

- signing in without the password, or using the session of somebody else
- doing or seeing something without the permission for it
- reaching the data of another company
- a request that crashes the server

Somebody who can write to the database directly gets around the permissions. That is known, and so is that a
stranger can lock a login for a while with wrong passwords.

Only the latest release gets fixes.

Use [GitHub's private report form](https://github.com/JellyPork/blood-erp/security/advisories/new).
Please don't open a public issue for it.
