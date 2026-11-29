# Effect UI snapshots

`@effect/ui` and `@effect/ui-kit` are not on npm. Their snapshots on pkg.pr.new can disappear, so
the tarballs the admin UI builds with are kept here, one folder per Effect-TS/ui commit.

| Folder | Commit | Source | SHA-256 |
| --- | --- | --- | --- |
| `1b89db4` | `1b89db4f3f99ea4996fc6b5065a0c3a25c728fad` (2026-11-29) | `https://pkg.pr.new/Effect-TS/ui/@effect/ui@1b89db4`, `…/@effect/ui-kit@1b89db4` | `ui.tgz` `12be8279…a9b546`, `ui-kit.tgz` `2430d835…cf1a61` |

To move to a newer commit: download both tarballs at the new short SHA into a new folder, check
the new `effect` peer range against the catalog, point `packages/backend/admin-ui/package.json` at
them, `pnpm install`, and delete the old folder in the same PR.
