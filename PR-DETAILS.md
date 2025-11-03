# Overview
This PR introduces two self-contained Clarity contracts to support a minimal network for signaling medication shortages/surpluses and recording transfer matches.

- inventory-signal: post/update/resolve inventory signals with urgency and anonymized site id.
- transfer-matching: open/accept/complete/void transfer tickets and attach a receipt hash.

No traits or cross-contract calls are used. Both contracts are independently deployable.

## What’s included
- Two contracts: `contracts/inventory-signal.clar`, `contracts/transfer-matching.clar`
- Updated `Clarinet.toml` and test scaffolding
- Validation and safety checks; `clarinet check` passes

## Rationale
Keep the design simple and privacy-aware:
- Bounded buffers for `drug-code`, `site-id`, and `receipt` to prevent state bloat
- Owner-only updates/resolution for signals
- Ticket lifecycle guards (acceptance, completion, voiding)
- No external dependencies for predictable execution

## How to test locally
- clarinet check
- clarinet console (invoke public functions and read-only queries)
- Optional: add TypeScript tests under `tests/`

## Follow-ups
- Off-chain indexing and UI for discovery and matching
- Additional metrics/export endpoints
