# Access control matrix

Source: `firestore.rules`. "Owner" means the caller's uid is in the guest's
`owners` list. Every cell is covered by a test in
`tool/firestore_rules_test/rules.test.js` unless marked otherwise.

## Guest workspaces

| Path | Signed out | Signed in, not owner | Signed in, holds recovery key | Owner |
| --- | --- | --- | --- | --- |
| `guests` (list) | ✗ | ✗ | ✗ | ✗ |
| `guests/{id}` get | ✗ | ✗ (✓ only if the doc has no owners yet) | ✗ until joined | ✓ |
| `guests/{id}` create | ✗ | ✓ only with `owners == [self]` | — | — |
| `guests/{id}` update | ✗ | Claim only if `owners` is empty | Add only self, with `joinKey` | ✓ (known fields only) |
| `guests/{id}` delete | ✗ | ✗ | ✗ | ✓ |
| `guests/{id}/keys/{key}` get | ✗ | ✗ | ✗ | ✗ |
| `guests/{id}/keys` list | ✗ | ✗ | ✗ | ✓ |
| `guests/{id}/keys/{key}` create / delete | ✗ | ✗ | ✗ | ✓ |
| `guests/{id}/transactions/*` | ✗ | ✗ | ✗ | ✓ (validated) |
| `guests/{id}/settings/*` | ✗ | ✗ | ✗ | ✓ (≤10 fields) |
| `guests/{id}/<anything else>` | ✗ | ✗ | ✗ | ✗ |

## Members and the rest

| Path | Signed out | Other user | The user themselves |
| --- | --- | --- | --- |
| `users/{uid}/**` | ✗ | ✗ | ✓ |
| `meta/**` | ✗ | ✗ | ✗ |
| `transactions/**` (old top level) | ✗ | ✗ | ✗ |
| Any other path | ✗ | ✗ | ✗ |

The rules as they stood before this review allowed ✓ in nearly every guest
cell for everyone, including signed-out callers.
