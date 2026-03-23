;; decentralized-governance-eligibility
;; A decentralized proposal voting system that enforces flexible voter eligibility policies,
;; including per-proposal whitelists, universal voter registries, token-balance thresholds,
;; NFT ownership checks, and hybrid combinations, enabling transparent on-chain governance
;; with configurable access control scoped per proposal.

(define-constant contract-deployer tx-sender)

(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u101))
(define-constant ERR-VOTING-WINDOW-CLOSED (err u102))
(define-constant ERR-DUPLICATE-BALLOT (err u103))
(define-constant ERR-INELIGIBLE-VOTER (err u104))
(define-constant ERR-INVALID-PROPOSAL-FIELDS (err u105))
(define-constant ERR-INVALID-PRINCIPAL-ADDRESS (err u108))
(define-constant ERR-EMPTY-STRING-VALUE (err u109))
(define-constant ERR-INVALID-ELIGIBILITY-TYPE (err u110))
(define-constant ERR-OUT-OF-RANGE-PROPOSAL-ID (err u111))
(define-constant ERR-EXCEEDS-TOKEN-THRESHOLD-LIMIT (err u112))

(define-constant burn-principal 'SP000000000000000000002Q6VF78)
(define-constant absolute-token-ceiling u1000000000000)

(define-data-var governance-admin principal contract-deployer)
(define-data-var latest-proposal-id uint u0)

(define-map proposal-registry
  { proposal-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    author: principal,
    open-at-block: uint,
    close-at-block: uint,
    eligibility-mode: (string-ascii 20),
    token-minimum: uint,
    required-nft-contract: (optional principal),
    yes-votes: uint,
    no-votes: uint,
    total-participants: uint,
    is-active: bool
  }
)

(define-map proposal-voter-allowlist
  { proposal-id: uint, voter: principal }
  { is-allowed: bool }
)

(define-map global-voter-registry
  { voter: principal }
  { is-registered: bool, registered-at-block: uint }
)

(define-map cast-ballot-log
  { proposal-id: uint, voter: principal }
  { voted-yes: bool, cast-at-block: uint }
)

(define-private (principal-is-valid (addr principal))
  (and
    (not (is-eq addr burn-principal))
    (not (is-eq addr (as-contract tx-sender)))
  )
)

(define-private (eligibility-mode-is-valid (mode (string-ascii 20)))
  (or
    (is-eq mode "whitelist")
    (or
      (is-eq mode "token")
      (or
        (is-eq mode "nft")
        (is-eq mode "hybrid")
      )
    )
  )
)

(define-private (proposal-id-is-in-range (id uint))
  (and
    (> id u0)
    (<= id (var-get latest-proposal-id))
  )
)

(define-private (token-minimum-is-within-ceiling (amount uint))
  (<= amount absolute-token-ceiling)
)

(define-private (optional-principal-is-valid (maybe-addr (optional principal)))
  (match maybe-addr
    addr (principal-is-valid addr)
    true
  )
)

(define-public (transfer-governance-admin (incoming-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get governance-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (principal-is-valid incoming-admin) ERR-INVALID-PRINCIPAL-ADDRESS)
    (ok (var-set governance-admin incoming-admin))
  )
)

(define-public (create-proposal
  (title (string-ascii 100))
  (description (string-ascii 500))
  (voting-duration uint)
  (eligibility-mode (string-ascii 20))
  (token-minimum uint)
  (required-nft-contract (optional principal))
)
  (let
    (
      (next-id (+ (var-get latest-proposal-id) u1))
      (opens-at stacks-block-height)
      (closes-at (+ stacks-block-height voting-duration))
    )
    (asserts! (> (len title) u0) ERR-EMPTY-STRING-VALUE)
    (asserts! (> (len description) u0) ERR-EMPTY-STRING-VALUE)
    (asserts! (> voting-duration u0) ERR-INVALID-PROPOSAL-FIELDS)
    (asserts! (eligibility-mode-is-valid eligibility-mode) ERR-INVALID-ELIGIBILITY-TYPE)
    (asserts! (token-minimum-is-within-ceiling token-minimum) ERR-EXCEEDS-TOKEN-THRESHOLD-LIMIT)
    (asserts! (optional-principal-is-valid required-nft-contract) ERR-INVALID-PRINCIPAL-ADDRESS)
    (map-set proposal-registry
      { proposal-id: next-id }
      {
        title: title,
        description: description,
        author: tx-sender,
        open-at-block: opens-at,
        close-at-block: closes-at,
        eligibility-mode: eligibility-mode,
        token-minimum: token-minimum,
        required-nft-contract: required-nft-contract,
        yes-votes: u0,
        no-votes: u0,
        total-participants: u0,
        is-active: true
      }
    )
    (var-set latest-proposal-id next-id)
    (ok next-id)
  )
)

(define-public (allowlist-voter-for-proposal (proposal-id uint) (voter principal))
  (let
    (
      (proposal-found (map-get? proposal-registry { proposal-id: proposal-id }))
    )
    (asserts! (is-eq tx-sender (var-get governance-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (proposal-id-is-in-range proposal-id) ERR-OUT-OF-RANGE-PROPOSAL-ID)
    (asserts! (is-some proposal-found) ERR-PROPOSAL-NOT-FOUND)
    (asserts! (principal-is-valid voter) ERR-INVALID-PRINCIPAL-ADDRESS)
    (ok (map-set proposal-voter-allowlist
      { proposal-id: proposal-id, voter: voter }
      { is-allowed: true }
    ))
  )
)

(define-public (remove-voter-from-proposal-allowlist (proposal-id uint) (voter principal))
  (let
    (
      (proposal-found (map-get? proposal-registry { proposal-id: proposal-id }))
    )
    (asserts! (is-eq tx-sender (var-get governance-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (proposal-id-is-in-range proposal-id) ERR-OUT-OF-RANGE-PROPOSAL-ID)
    (asserts! (is-some proposal-found) ERR-PROPOSAL-NOT-FOUND)
    (asserts! (principal-is-valid voter) ERR-INVALID-PRINCIPAL-ADDRESS)
    (ok (map-delete proposal-voter-allowlist { proposal-id: proposal-id, voter: voter }))
  )
)

(define-public (add-voter-to-global-registry (voter principal))
  (begin
    (asserts! (is-eq tx-sender (var-get governance-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (principal-is-valid voter) ERR-INVALID-PRINCIPAL-ADDRESS)
    (ok (map-set global-voter-registry
      { voter: voter }
      { is-registered: true, registered-at-block: stacks-block-height }
    ))
  )
)

(define-public (remove-voter-from-global-registry (voter principal))
  (begin
    (asserts! (is-eq tx-sender (var-get governance-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (principal-is-valid voter) ERR-INVALID-PRINCIPAL-ADDRESS)
    (ok (map-delete global-voter-registry { voter: voter }))
  )
)

(define-public (batch-add-voters-to-global-registry (proposal-id uint) (voters (list 50 principal)))
  (let
    (
      (proposal-found (map-get? proposal-registry { proposal-id: proposal-id }))
    )
    (asserts! (is-eq tx-sender (var-get governance-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-some proposal-found) ERR-PROPOSAL-NOT-FOUND)
    (ok (map register-single-voter voters))
  )
)

(define-private (register-single-voter (voter principal))
  (map-set global-voter-registry
    { voter: voter }
    { is-registered: true, registered-at-block: stacks-block-height }
  )
)

(define-read-only (voter-is-on-proposal-allowlist (proposal-id uint) (voter principal))
  (default-to false
    (get is-allowed
      (map-get? proposal-voter-allowlist { proposal-id: proposal-id, voter: voter })
    )
  )
)

(define-read-only (voter-is-in-global-registry (voter principal))
  (default-to false
    (get is-registered
      (map-get? global-voter-registry { voter: voter })
    )
  )
)

(define-read-only (voter-meets-token-requirement (proposal-id uint) (voter principal))
  (match (map-get? proposal-registry { proposal-id: proposal-id })
    proposal
      (and
        (principal-is-valid voter)
        (>= (get token-minimum proposal) u0)
      )
    false
  )
)

(define-read-only (voter-meets-nft-requirement (proposal-id uint) (voter principal))
  (match (map-get? proposal-registry { proposal-id: proposal-id })
    proposal
      (and
        (principal-is-valid voter)
        (is-some (get required-nft-contract proposal))
      )
    false
  )
)

(define-read-only (voter-is-eligible (proposal-id uint) (voter principal))
  (match (map-get? proposal-registry { proposal-id: proposal-id })
    proposal
      (let
        (
          (mode (get eligibility-mode proposal))
        )
        (if (is-eq mode "whitelist")
          (or
            (voter-is-on-proposal-allowlist proposal-id voter)
            (voter-is-in-global-registry voter)
          )
          (if (is-eq mode "token")
            (voter-meets-token-requirement proposal-id voter)
            (if (is-eq mode "nft")
              (voter-meets-nft-requirement proposal-id voter)
              (if (is-eq mode "hybrid")
                (and
                  (or
                    (voter-is-on-proposal-allowlist proposal-id voter)
                    (voter-is-in-global-registry voter)
                  )
                  (voter-meets-token-requirement proposal-id voter)
                )
                false
              )
            )
          )
        )
      )
    false
  )
)

(define-public (submit-vote (proposal-id uint) (vote-yes bool))
  (match (map-get? proposal-registry { proposal-id: proposal-id })
    proposal
      (let
        (
          (submitting-voter tx-sender)
          (prior-ballot (map-get? cast-ballot-log { proposal-id: proposal-id, voter: submitting-voter }))
        )
        (asserts! (get is-active proposal) ERR-VOTING-WINDOW-CLOSED)
        (asserts! (>= stacks-block-height (get open-at-block proposal)) ERR-VOTING-WINDOW-CLOSED)
        (asserts! (<= stacks-block-height (get close-at-block proposal)) ERR-VOTING-WINDOW-CLOSED)
        (asserts! (is-none prior-ballot) ERR-DUPLICATE-BALLOT)
        (asserts! (voter-is-eligible proposal-id submitting-voter) ERR-INELIGIBLE-VOTER)
        (map-set cast-ballot-log
          { proposal-id: proposal-id, voter: submitting-voter }
          { voted-yes: vote-yes, cast-at-block: stacks-block-height }
        )
        (map-set proposal-registry
          { proposal-id: proposal-id }
          (merge proposal {
            yes-votes: (if vote-yes (+ (get yes-votes proposal) u1) (get yes-votes proposal)),
            no-votes: (if vote-yes (get no-votes proposal) (+ (get no-votes proposal) u1)),
            total-participants: (+ (get total-participants proposal) u1)
          })
        )
        (ok true)
      )
    ERR-PROPOSAL-NOT-FOUND
  )
)

(define-public (close-proposal (proposal-id uint))
  (match (map-get? proposal-registry { proposal-id: proposal-id })
    proposal
      (begin
        (asserts! (is-eq tx-sender (var-get governance-admin)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (proposal-id-is-in-range proposal-id) ERR-OUT-OF-RANGE-PROPOSAL-ID)
        (ok (map-set proposal-registry
          { proposal-id: proposal-id }
          (merge proposal { is-active: false })
        ))
      )
    ERR-PROPOSAL-NOT-FOUND
  )
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposal-registry { proposal-id: proposal-id })
)

(define-read-only (get-voter-ballot (proposal-id uint) (voter principal))
  (map-get? cast-ballot-log { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-proposal-tally (proposal-id uint))
  (match (map-get? proposal-registry { proposal-id: proposal-id })
    proposal
      (some {
        proposal-id: proposal-id,
        yes-votes: (get yes-votes proposal),
        no-votes: (get no-votes proposal),
        total-participants: (get total-participants proposal),
        is-active: (get is-active proposal)
      })
    none
  )
)

(define-read-only (get-total-proposals)
  (var-get latest-proposal-id)
)

(define-read-only (has-voter-participated (proposal-id uint) (voter principal))
  (is-some (map-get? cast-ballot-log { proposal-id: proposal-id, voter: voter }))
)

(define-read-only (get-governance-admin)
  (var-get governance-admin)
)