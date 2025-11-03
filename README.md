# Pharmacy-Stock-Alert

Network to share critical medication shortages and surplus rebalancing.

This repository contains a Clarinet project for two Clarity smart contracts that enable:
- Anonymous publication of inventory shortage/surplus signals by pharmacies/hospitals.
- Matching of surplus to shortage and issuance of a transfer ticket with receipt confirmation.

The system is designed to be simple, transparent, and privacy‑preserving with no cross‑contract calls or traits.

## Contracts

1) inventory-signal
- Purpose: Let participants publish an inventory signal for a given `drug-code` with `stock-level` and `urgency` plus an anonymized site identifier.
- Core features:
  - Post a signal (shortage or surplus) with bounded inputs and anti-spam guardrails per address.
  - Update/cancel a previously posted signal by its ID.
  - List and paginate open signals; mark resolved.
  - Metrics counters for total signals posted and active counts.

2) transfer-matching
- Purpose: Allow counterparties to record a match from a surplus to a shortage and generate a transfer ticket with a subsequent receipt.
- Core features:
  - Create a transfer ticket referencing a `drug-code`, quantity, and two principals (surplus and shortage posters).
  - Ticket lifecycle: `open → accepted → completed/void` with timestamps.
  - Post a receipt hash after fulfillment.
  - Simple dispute/void path by creator if not accepted.

Note: There are no cross-contract calls. Each contract is self‑contained by design.

## Data model highlights
- IDs are incremental `uint`s scoped to the contract.
- `drug-code` is a fixed‐length ASCII buffer (e.g., GS1, NDC, etc.).
- `urgency` is an enum represented as a bounded `uint`.
- Signals are stored in persistent maps keyed by ID, with owner address and timestamps.
- Transfer tickets reference principals and include lifecycle flags and optional receipt hash.

## Workflow
1. A participant posts a signal in `inventory-signal` (shortage or surplus) with a stock level and urgency.
2. Counterparty discovers compatible signal off‑chain (indexer/UI).
3. Either party opens a ticket in `transfer-matching` specifying quantity and drug code.
4. Counterparty accepts; upon fulfillment, the receiver posts a receipt hash.
5. Ticket is closed as completed; signals can be marked resolved.

## Development
Requires:
- Clarinet (see https://docs.hiro.so/clarinet)
- Node.js (optional, for project scripts)
- GitHub CLI (optional, for PR tooling)

Common commands:
- `clarinet check` — type/syntax checks for all contracts in `contracts/`.
- `clarinet console` — interactive console.
- `clarinet test` — run JavaScript tests (if any under `tests/`).

## Project structure
- `Clarinet.toml` — Clarinet configuration
- `contracts/` — Clarity smart contracts (added on development branch)
- `tests/` — Test scaffolding
- `settings/` — Network settings
- `.vscode/` — Editor tasks and settings
- `package.json` — Project metadata and helper scripts

## Security and privacy
- Anonymized site identifier: caller-provided text; keep it non‑identifying.
- Inputs are validated and length‑bounded to prevent state bloat.
- No admin keys or upgraders; only caller‑controlled records.

## License
MIT
