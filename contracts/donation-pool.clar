;; ImpactTrace Donation Pool Contract
;; Clarity v2 (assuming latest syntax as of 2025, compatible with Stacks 2.1+)
;; Manages donation pools for various causes, supports STX and SIP-10 token donations,
;; with metadata, admin controls, pausing, and robust error handling.

(define-constant ERR-NOT-AUTHORIZED u100)
(define-constant ERR-INSUFFICIENT-AMOUNT u101)
(define-constant ERR-POOL-NOT-FOUND u102)
(define-constant ERR-PAUSED u103)
(define-constant ERR-ZERO-ADDRESS u104)
(define-constant ERR-INVALID-POOL-ID u105)
(define-constant ERR-METADATA-TOO-LONG u106)
(define-constant ERR-ALREADY-EXISTS u107)
(define-constant ERR-TRANSFER-FAILED u108)
(define-constant ERR-INVALID-TOKEN u109)

;; Token metadata constants
(define-constant MAX-METADATA-LEN u512) ;; Max length for pool descriptions

;; Admin and contract state
(define-data-var admin principal tx-sender)
(define-data-var paused bool false)
(define-data-var next-pool-id uint u1)

;; Pool data structures
(define-map pools uint 
  {
    creator: principal,
    description: (string-utf8 512),
    stx-balance: uint,
    active: bool
  }
)

;; Map for token balances per pool (principal is the token contract)
(define-map pool-token-balances {pool-id: uint, token: principal} uint)

;; Map for donor contributions (for tracking, optional feature)
(define-map donor-contributions {pool-id: uint, donor: principal, token: (optional principal)} uint)

;; Trait for SIP-10 fungible tokens
(define-trait ft-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-balance (principal) (response uint uint))
  )
)

;; Private helper: is-admin
(define-private (is-admin)
  (is-eq tx-sender (var-get admin))
)

;; Private helper: ensure not paused
(define-private (ensure-not-paused)
  (asserts! (not (var-get paused)) (err ERR-PAUSED))
)

;; Private helper: validate pool id
(define-private (validate-pool-id (pool-id uint))
  (asserts! (> pool-id u0) (err ERR-INVALID-POOL-ID))
  (asserts! (is-some (map-get? pools pool-id)) (err ERR-POOL-NOT-FOUND))
  (ok true)
)

;; Transfer admin rights
(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-admin) (err ERR-NOT-AUTHORIZED))
    (asserts! (not (is-eq new-admin tx-sender)) (err ERR-ZERO-ADDRESS)) ;; Prevent self-lockout, but allow any non-zero
    (var-set admin new-admin)
    (print { event: "admin-transfer", new-admin: new-admin })
    (ok true)
  )
)

;; Pause/unpause the contract
(define-public (set-paused (pause bool))
  (begin
    (asserts! (is-admin) (err ERR-NOT-AUTHORIZED))
    (var-set paused pause)
    (print { event: "pause-status", paused: pause })
    (ok pause)
  )
)

;; Create a new donation pool
(define-public (create-pool (description (string-utf8 512)))
  (begin
    (ensure-not-paused)
    (asserts! (<= (len description) MAX-METADATA-LEN) (err ERR-METADATA-TOO-LONG))
    (let ((pool-id (var-get next-pool-id)))
      (asserts! (is-none (map-get? pools pool-id)) (err ERR-ALREADY-EXISTS))
      (map-set pools pool-id
        {
          creator: tx-sender,
          description: description,
          stx-balance: u0,
          active: true
        }
      )
      (var-set next-pool-id (+ pool-id u1))
      (print { event: "pool-created", pool-id: pool-id, creator: tx-sender, description: description })
      (ok pool-id)
    )
  )
)

;; Deactivate a pool (admin only)
(define-public (deactivate-pool (pool-id uint))
  (begin
    (asserts! (is-admin) (err ERR-NOT-AUTHORIZED))
    (try! (validate-pool-id pool-id))
    (let ((pool (unwrap-panic (map-get? pools pool-id))))
      (map-set pools pool-id (merge pool { active: false }))
      (print { event: "pool-deactivated", pool-id: pool-id })
      (ok true)
    )
  )
)

;; Donate STX to a pool
(define-public (donate-stx (pool-id uint) (amount uint))
  (begin
    (ensure-not-paused)
    (asserts! (> amount u0) (err ERR-INSUFFICIENT-AMOUNT))
    (try! (validate-pool-id pool-id))
    (let ((pool (unwrap-panic (map-get? pools pool-id))))
      (asserts! (get active pool) (err ERR-POOL-NOT-FOUND)) ;; Only active pools
      (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
      (map-set pools pool-id (merge pool { stx-balance: (+ (get stx-balance pool) amount) }))
      (map-set donor-contributions {pool-id: pool-id, donor: tx-sender, token: none} 
        (+ amount (default-to u0 (map-get? donor-contributions {pool-id: pool-id, donor: tx-sender, token: none}))))
      (print { event: "donation-stx", pool-id: pool-id, donor: tx-sender, amount: amount })
      (ok true)
    )
  )
)

;; Donate SIP-10 tokens to a pool
(define-public (donate-token (pool-id uint) (amount uint) (token-contract <ft-trait>))
  (begin
    (ensure-not-paused)
    (asserts! (> amount u0) (err ERR-INSUFFICIENT-AMOUNT))
    (try! (validate-pool-id pool-id))
    (let ((pool (unwrap-panic (map-get? pools pool-id)))
          (token-principal (contract-call? token-contract get-balance tx-sender))) ;; Dummy call to validate trait
      (asserts! (get active pool) (err ERR-POOL-NOT-FOUND))
      (asserts! (is-ok (contract-call? token-contract transfer amount tx-sender (as-contract tx-sender) none)) (err ERR-TRANSFER-FAILED))
      (let ((key {pool-id: pool-id, token: (contract-of token-contract)}))
        (map-set pool-token-balances key 
          (+ amount (default-to u0 (map-get? pool-token-balances key))))
        (map-set donor-contributions {pool-id: pool-id, donor: tx-sender, token: (some (contract-of token-contract))} 
          (+ amount (default-to u0 (map-get? donor-contributions {pool-id: pool-id, donor: tx-sender, token: (some (contract-of token-contract))}))))
        (print { event: "donation-token", pool-id: pool-id, donor: tx-sender, amount: amount, token: (contract-of token-contract) })
        (ok true)
      )
    )
  )
)

;; Read-only: get pool info
(define-read-only (get-pool-info (pool-id uint))
  (match (map-get? pools pool-id)
    pool (ok pool)
    (err ERR-POOL-NOT-FOUND)
  )
)

;; Read-only: get pool STX balance
(define-read-only (get-pool-stx-balance (pool-id uint))
  (match (map-get? pools pool-id)
    pool (ok (get stx-balance pool))
    (err ERR-POOL-NOT-FOUND)
  )
)

;; Read-only: get pool token balance
(define-read-only (get-pool-token-balance (pool-id uint) (token principal))
  (ok (default-to u0 (map-get? pool-token-balances {pool-id: pool-id, token: token})))
)

;; Read-only: get donor contribution
(define-read-only (get-donor-contribution (pool-id uint) (donor principal) (token (optional principal)))
  (ok (default-to u0 (map-get? donor-contributions {pool-id: pool-id, donor: donor, token: token})))
)

;; Read-only: get next pool id
(define-read-only (get-next-pool-id)
  (ok (var-get next-pool-id))
)

;; Read-only: get admin
(define-read-only (get-admin)
  (ok (var-get admin))
)

;; Read-only: check if paused
(define-read-only (is-paused)
  (ok (var-get paused))
)

;; Admin: withdraw STX from pool to treasury (assuming integration, but for now admin withdraw)
(define-public (admin-withdraw-stx (pool-id uint) (amount uint) (recipient principal))
  (begin
    (asserts! (is-admin) (err ERR-NOT-AUTHORIZED))
    (try! (validate-pool-id pool-id))
    (let ((pool (unwrap-panic (map-get? pools pool-id))))
      (asserts! (>= (get stx-balance pool) amount) (err ERR-INSUFFICIENT-AMOUNT))
      (map-set pools pool-id (merge pool { stx-balance: (- (get stx-balance pool) amount) }))
      (as-contract (try! (stx-transfer? amount tx-sender recipient)))
      (print { event: "withdraw-stx", pool-id: pool-id, amount: amount, recipient: recipient })
      (ok true)
    )
  )
)

;; Admin: withdraw token from pool
(define-public (admin-withdraw-token (pool-id uint) (amount uint) (token-contract <ft-trait>) (recipient principal))
  (begin
    (asserts! (is-admin) (err ERR-NOT-AUTHORIZED))
    (try! (validate-pool-id pool-id))
    (let ((key {pool-id: pool-id, token: (contract-of token-contract)})
          (balance (default-to u0 (map-get? pool-token-balances key))))
      (asserts! (>= balance amount) (err ERR-INSUFFICIENT-AMOUNT))
      (map-set pool-token-balances key (- balance amount))
      (as-contract (try! (contract-call? token-contract transfer amount tx-sender recipient none)))
      (print { event: "withdraw-token", pool-id: pool-id, amount: amount, token: (contract-of token-contract), recipient: recipient })
      (ok true)
    )
  )
)