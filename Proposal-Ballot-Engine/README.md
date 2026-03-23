# decentralized-governance-eligibility

A decentralized proposal voting system deployed on the Stacks blockchain. The contract enforces flexible, per-proposal voter eligibility policies through four configurable modes: per-proposal whitelists, a universal voter registry, token-balance thresholds, NFT ownership checks, and hybrid combinations of the above. All governance state is stored and enforced entirely on-chain.

---

## Table of Contents

- [Overview](#overview)
- [Constants](#constants)
- [Data Structures](#data-structures)
- [Eligibility Modes](#eligibility-modes)
- [Public Functions](#public-functions)
- [Read-Only Functions](#read-only-functions)
- [Error Reference](#error-reference)
- [Access Control](#access-control)
- [Deployment Notes](#deployment-notes)

---

## Overview

The contract allows a governance administrator to create proposals with configurable voting windows and eligibility rules. Voters submit a single yes or no ballot per proposal. The contract tracks vote tallies, participant counts, and individual ballot records. Proposals can be manually closed by the admin at any time.

---

## Constants

| Constant | Value | Description |
|---|---|---|
| `contract-deployer` | `tx-sender` at deploy time | Initial governance admin |
| `burn-principal` | `SP000000000000000000002Q6VF78` | Excluded from valid principal checks |
| `absolute-token-ceiling` | `u1000000000000` | Maximum allowed token-minimum per proposal |

---

## Data Structures

### `proposal-registry`

Stores the full state of each proposal.

| Field | Type | Description |
|---|---|---|
| `title` | `string-ascii 100` | Short title of the proposal |
| `description` | `string-ascii 500` | Full description of the proposal |
| `author` | `principal` | Address that created the proposal |
| `open-at-block` | `uint` | Block height at which voting opens |
| `close-at-block` | `uint` | Block height at which voting closes |
| `eligibility-mode` | `string-ascii 20` | One of: `whitelist`, `token`, `nft`, `hybrid` |
| `token-minimum` | `uint` | Minimum token balance required (for `token` and `hybrid` modes) |
| `required-nft-contract` | `optional principal` | NFT contract principal (for `nft` and `hybrid` modes) |
| `yes-votes` | `uint` | Cumulative yes vote count |
| `no-votes` | `uint` | Cumulative no vote count |
| `total-participants` | `uint` | Total number of unique voters |
| `is-active` | `bool` | Whether the proposal is still open |

### `proposal-voter-allowlist`

Tracks per-proposal voter whitelists. Keyed by `proposal-id` and `voter`.

### `global-voter-registry`

Tracks globally registered voters. Includes the block height at which the voter was registered.

### `cast-ballot-log`

Records each cast ballot. Keyed by `proposal-id` and `voter`. Stores the vote direction and the block height at which the ballot was cast.

---

## Eligibility Modes

Each proposal is assigned one eligibility mode at creation time. The mode cannot be changed after creation.

**`whitelist`**
The voter must either appear on the proposal-specific allowlist or be present in the global voter registry.

**`token`**
The voter must hold a token balance that meets or exceeds the proposal's `token-minimum`. The minimum is validated structurally at creation time; actual balance lookup requires an off-chain or cross-contract integration layer not included in this contract.

**`nft`**
The voter must be the owner of an NFT from the specified `required-nft-contract`. NFT ownership validation is structurally enforced at creation time; live ownership lookup requires integration with the referenced contract.

**`hybrid`**
The voter must satisfy both the whitelist/registry condition and the token-minimum condition simultaneously.

---

## Public Functions

### `transfer-governance-admin`

```clarity
(transfer-governance-admin (incoming-admin principal))
```

Transfers admin control to a new principal. Only the current governance admin may call this. The incoming address must be a valid, non-burn principal.

---

### `create-proposal`

```clarity
(create-proposal
  (title (string-ascii 100))
  (description (string-ascii 500))
  (voting-duration uint)
  (eligibility-mode (string-ascii 20))
  (token-minimum uint)
  (required-nft-contract (optional principal))
)
```

Creates a new proposal. The proposal ID is auto-incremented. Voting opens immediately at the current block height and closes after `voting-duration` blocks. Returns the new proposal ID on success.

Validation enforced:
- `title` and `description` must be non-empty
- `voting-duration` must be greater than zero
- `eligibility-mode` must be one of the four valid values
- `token-minimum` must not exceed `absolute-token-ceiling`
- `required-nft-contract`, if provided, must be a valid principal

---

### `allowlist-voter-for-proposal`

```clarity
(allowlist-voter-for-proposal (proposal-id uint) (voter principal))
```

Adds a voter to the allowlist for a specific proposal. Admin only.

---

### `remove-voter-from-proposal-allowlist`

```clarity
(remove-voter-from-proposal-allowlist (proposal-id uint) (voter principal))
```

Removes a voter from a specific proposal's allowlist. Admin only.

---

### `add-voter-to-global-registry`

```clarity
(add-voter-to-global-registry (voter principal))
```

Registers a voter in the global registry. Stores the current block height as the registration timestamp. Admin only.

---

### `remove-voter-from-global-registry`

```clarity
(remove-voter-from-global-registry (voter principal))
```

Removes a voter from the global registry. Admin only.

---

### `batch-add-voters-to-global-registry`

```clarity
(batch-add-voters-to-global-registry (proposal-id uint) (voters (list 50 principal)))
```

Registers up to 50 voters into the global registry in a single call. Requires the referenced proposal to exist. Admin only.

---

### `submit-vote`

```clarity
(submit-vote (proposal-id uint) (vote-yes bool))
```

Casts a ballot on an active proposal. The caller must be eligible under the proposal's configured mode. Each voter may submit exactly one ballot per proposal. Passing `true` for `vote-yes` records a yes vote; `false` records a no vote.

Validation enforced:
- Proposal must be active (`is-active` is true)
- Current block height must be within `open-at-block` and `close-at-block`
- Voter must not have previously voted on this proposal
- Voter must satisfy the proposal's eligibility mode

---

### `close-proposal`

```clarity
(close-proposal (proposal-id uint))
```

Manually deactivates a proposal by setting `is-active` to false. Admin only. Proposals can be closed before the voting window expires.

---

## Read-Only Functions

### `get-proposal`

```clarity
(get-proposal (proposal-id uint))
```

Returns the full proposal record as an optional, or `none` if not found.

---

### `get-voter-ballot`

```clarity
(get-voter-ballot (proposal-id uint) (voter principal))
```

Returns the ballot record for a specific voter on a specific proposal, or `none` if no ballot has been cast.

---

### `get-proposal-tally`

```clarity
(get-proposal-tally (proposal-id uint))
```

Returns a summary of the vote counts for a proposal: `yes-votes`, `no-votes`, `total-participants`, and `is-active`.

---

### `get-total-proposals`

```clarity
(get-total-proposals)
```

Returns the total number of proposals created.

---

### `voter-is-eligible`

```clarity
(voter-is-eligible (proposal-id uint) (voter principal))
```

Returns `true` if the voter satisfies the eligibility conditions of the given proposal under its configured mode.

---

### `voter-is-on-proposal-allowlist`

```clarity
(voter-is-on-proposal-allowlist (proposal-id uint) (voter principal))
```

Returns `true` if the voter is explicitly allowlisted for the given proposal.

---

### `voter-is-in-global-registry`

```clarity
(voter-is-in-global-registry (voter principal))
```

Returns `true` if the voter is present in the global voter registry.

---

### `voter-meets-token-requirement`

```clarity
(voter-meets-token-requirement (proposal-id uint) (voter principal))
```

Returns `true` if the voter is a valid principal and the proposal has a token-minimum set. Note: live balance verification requires off-chain or cross-contract integration.

---

### `voter-meets-nft-requirement`

```clarity
(voter-meets-nft-requirement (proposal-id uint) (voter principal))
```

Returns `true` if the voter is a valid principal and the proposal has a required NFT contract set. Note: live ownership verification requires off-chain or cross-contract integration.

---

### `has-voter-participated`

```clarity
(has-voter-participated (proposal-id uint) (voter principal))
```

Returns `true` if the voter has already cast a ballot on the given proposal.

---

### `get-governance-admin`

```clarity
(get-governance-admin)
```

Returns the current governance admin principal.

---

## Error Reference

| Constant | Code | Trigger Condition |
|---|---|---|
| `ERR-UNAUTHORIZED-ACCESS` | `u100` | Caller is not the governance admin |
| `ERR-PROPOSAL-NOT-FOUND` | `u101` | Proposal ID does not exist in the registry |
| `ERR-VOTING-WINDOW-CLOSED` | `u102` | Proposal is inactive or outside the voting window |
| `ERR-DUPLICATE-BALLOT` | `u103` | Voter has already submitted a ballot for this proposal |
| `ERR-INELIGIBLE-VOTER` | `u104` | Voter does not satisfy the proposal's eligibility mode |
| `ERR-INVALID-PROPOSAL-FIELDS` | `u105` | One or more proposal fields failed validation (e.g. zero duration) |
| `ERR-INVALID-PRINCIPAL-ADDRESS` | `u108` | Provided principal is the burn address or the contract itself |
| `ERR-EMPTY-STRING-VALUE` | `u109` | Title or description is an empty string |
| `ERR-INVALID-ELIGIBILITY-TYPE` | `u110` | Eligibility mode is not one of the four accepted values |
| `ERR-OUT-OF-RANGE-PROPOSAL-ID` | `u111` | Proposal ID is zero or exceeds the latest known proposal ID |
| `ERR-EXCEEDS-TOKEN-THRESHOLD-LIMIT` | `u112` | Token minimum exceeds the `absolute-token-ceiling` constant |

---

## Access Control

The contract uses a single privileged role: governance admin. The deployer is set as the initial admin at deploy time. Admin rights can be transferred to another valid principal via `transfer-governance-admin`. There is no multi-sig or timelock on admin actions in this version.

Functions restricted to the governance admin:

- `transfer-governance-admin`
- `allowlist-voter-for-proposal`
- `remove-voter-from-proposal-allowlist`
- `add-voter-to-global-registry`
- `remove-voter-from-global-registry`
- `batch-add-voters-to-global-registry`
- `close-proposal`

All other public functions are callable by any principal.

---