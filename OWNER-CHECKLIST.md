# Owner checklist: code.dlang.org for exponentialcms-client

code.dlang.org (the DUB registry) has no upload and no API key: it reads the package from its GitHub repository. Once
the repository is registered, every tag `v<version>` becomes a version of the package by itself, within about half an
hour. The name `exponentialcms-client` was free on code.dlang.org on 2026-12-16.

**State (2026-12-17): waiting for the owner.** 0.0.1 and 0.0.2 are GitHub releases (tags `v0.0.1`, `v0.0.2`); the package is not
registered yet. Until it is, projects take the client straight from this repository (README, Install).

## 1. The account

1. Open <https://code.dlang.org/login> and sign up (or log in) with the address that is to own the package; confirm
   the address.
2. Optional: an organization of the account (Account, Organizations) for more owners later.

## 2. Register the package

1. **My packages**, **Register new package**.
2. Repository type **GitHub**, owner `se7enxweb`, project `exponentialcms-client-d`.
3. **Register package**. code.dlang.org reads `dub.json` (name `exponentialcms-client`) and the tags; `0.0.1` appears
   at <https://code.dlang.org/packages/exponentialcms-client> after the next update run (usually under 30 minutes;
   **Trigger manual update** on the package page makes it sooner).

The repository is public, so code.dlang.org needs no token for it.

## 3. Check

```sh
curl -s https://code.dlang.org/api/packages/exponentialcms-client/info | head -c 300
dub add exponentialcms-client     # in any DUB project
```

## Afterwards

- Every later tag `v<version>` is published by itself; nothing to do per release.
- More owners: the package page, **Manage**, share it with an organization of code.dlang.org.
- A version can be hidden on code.dlang.org but never replaced: a fix is the next version (README, Versions).
