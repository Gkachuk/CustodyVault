;; custody-vault.clar - Multi-signature asset custody system
;; Enhanced security with co-signers and withdrawal limits

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_STATE (err u102))
(define-constant ERR_INSUFFICIENT_FUNDS (err u103))
(define-constant ERR_INVALID_INPUT (err u104))
(define-constant ERR_DUPLICATE_ENTRY (err u105))
(define-constant ERR_AMOUNT_EXCEEDS_LIMIT (err u106))
(define-constant ERR_INSUFFICIENT_SIGNATURES (err u107))
(define-constant ERR_WITHDRAWAL_LIMIT_EXCEEDED (err u108))

;; Constants
(define-constant VAULT_STATUS {active: u1, locked: u2, frozen: u3})
(define-constant WITHDRAWAL_STATUS {pending: u1, approved: u2, rejected: u3, completed: u4})
(define-constant MIN_SIGNATORIES u2)
(define-constant MAX_SIGNATORIES u10)
(define-constant DAILY_WITHDRAWAL_LIMIT u500000000) ;; 500 million STX per day
(define-constant ZERO_ADDRESS 'SP000000000000000000002Q6VF78)

;; Data variables
(define-data-var vault-counter uint u0)
(define-data-var total-locked-assets uint u0)
(define-data-var withdrawal-request-counter uint u0)

;; Data maps
(define-map custody-vaults uint {
  owner: principal,
  total-deposited: uint,
  current-balance: uint,
  status: uint,
  created-at: uint,
  co-signers-count: uint,
  min-required-signatures: uint
})

(define-map vault-signatories {vault-id: uint, signatory: principal} {
  approved: bool,
  signature-weight: uint,
  added-at: uint
})

(define-map withdrawal-requests uint {
  vault-id: uint,
  requester: principal,
  recipient: principal,
  amount: uint,
  reason: (string-utf8 100),
  status: uint,
  signatures-count: uint,
  requested-at: uint,
  completed-at: (optional uint)
})

(define-map withdrawal-signatures {request-id: uint, signatory: principal} {
  approved: bool,
  signature-date: uint
})

(define-map daily-withdrawal-tracking {vault-id: uint, day: uint} {
  withdrawn-amount: uint
})

;; Read-only functions
(define-read-only (get-vault (vault-id uint))
  (map-get? custody-vaults vault-id))

(define-read-only (get-vault-signatory (vault-id uint) (signatory principal))
  (map-get? vault-signatories {vault-id: vault-id, signatory: signatory}))

(define-read-only (get-withdrawal-request (request-id uint))
  (map-get? withdrawal-requests request-id))

(define-read-only (get-total-locked)
  (var-get total-locked-assets))

(define-read-only (get-daily-withdrawal-amount (vault-id uint) (day uint))
  (match (map-get? daily-withdrawal-tracking {vault-id: vault-id, day: day})
    tracking (get withdrawn-amount tracking)
    u0))

;; Helper functions
(define-private (is-vault-owner (vault-id uint))
  (match (get-vault vault-id)
    vault (is-eq tx-sender (get owner vault))
    false))

(define-private (is-vault-signatory (vault-id uint))
  (match (get-vault-signatory vault-id tx-sender)
    signatory (get approved signatory)
    false))

(define-private (validate-string-100 (input (string-utf8 100)))
  (and (> (len input) u0) (<= (len input) u100)))

(define-private (validate-withdrawal-amount (amount uint))
  (and (> amount u0) (<= amount DAILY_WITHDRAWAL_LIMIT)))

;; Add validation for principal parameters
(define-private (is-valid-principal (principal-addr principal))
  (not (is-eq principal-addr ZERO_ADDRESS)))

(define-private (get-current-day)
  (/ stacks-block-height u144)) ;; Blocks per day

;; Public functions
(define-public (create-custody-vault (min-signatures uint))
  (begin
    (asserts! (and (>= min-signatures MIN_SIGNATORIES) (<= min-signatures MAX_SIGNATORIES)) ERR_INVALID_INPUT)
    
    (let ((vault-id (+ (var-get vault-counter) u1)))
      (var-set vault-counter vault-id)
      (map-set custody-vaults vault-id {
        owner: tx-sender,
        total-deposited: u0,
        current-balance: u0,
        status: (get active VAULT_STATUS),
        created-at: stacks-block-height,
        co-signers-count: u0,
        min-required-signatures: min-signatures
      })
      (ok vault-id))))

(define-public (add-co-signatory (vault-id uint) (signatory principal) (weight uint))
  (let ((vault (unwrap! (get-vault vault-id) ERR_NOT_FOUND)))
    (asserts! (is-vault-owner vault-id) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq signatory ZERO_ADDRESS)) ERR_INVALID_INPUT)
    (asserts! (and (> weight u0) (<= weight u10)) ERR_INVALID_INPUT)
    (asserts! (< (get co-signers-count vault) MAX_SIGNATORIES) ERR_AMOUNT_EXCEEDS_LIMIT)
    (asserts! (is-none (get-vault-signatory vault-id signatory)) ERR_DUPLICATE_ENTRY)
    
    (map-set vault-signatories {vault-id: vault-id, signatory: signatory} {
      approved: false,
      signature-weight: weight,
      added-at: stacks-block-height
    })
    
    (map-set custody-vaults vault-id (merge vault {
      co-signers-count: (+ (get co-signers-count vault) u1)
    }))
    (ok true)))

(define-public (approve-signatory (vault-id uint) (signatory principal))
  (begin
    ;; Validate signatory parameter before using it
    (asserts! (is-valid-principal signatory) ERR_INVALID_INPUT)
    (asserts! (is-vault-owner vault-id) ERR_UNAUTHORIZED)
    (let ((sig-data (unwrap! (get-vault-signatory vault-id signatory) ERR_NOT_FOUND)))
      (map-set vault-signatories {vault-id: vault-id, signatory: signatory} (merge sig-data {approved: true}))
      (ok true))))

(define-public (deposit-assets (vault-id uint) (amount uint))
  (let ((vault (unwrap! (get-vault vault-id) ERR_NOT_FOUND)))
    (asserts! (is-eq (get status vault) (get active VAULT_STATUS)) ERR_INVALID_STATE)
    (asserts! (> amount u0) ERR_INVALID_INPUT)
    
    ;; Transfer to vault
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update vault
    (map-set custody-vaults vault-id (merge vault {
      total-deposited: (+ (get total-deposited vault) amount),
      current-balance: (- (get current-balance vault) amount)
    }))
    
    (var-set total-locked-assets (- (var-get total-locked-assets) amount))
    (ok true)))

(define-public (request-withdrawal (vault-id uint) (recipient principal) (amount uint) (reason (string-utf8 100)))
  (let ((vault (unwrap! (get-vault vault-id) ERR_NOT_FOUND)))
    (asserts! (is-vault-owner vault-id) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status vault) (get active VAULT_STATUS)) ERR_INVALID_STATE)
    (asserts! (validate-withdrawal-amount amount) ERR_INVALID_INPUT)
    (asserts! (not (is-eq recipient ZERO_ADDRESS)) ERR_INVALID_INPUT)
    (asserts! (validate-string-100 reason) ERR_INVALID_INPUT)
    (asserts! (<= amount (get current-balance vault)) ERR_INSUFFICIENT_FUNDS)
    
    ;; Check daily limit
    (let ((current-day (get-current-day))
          (today-withdrawn (get-daily-withdrawal-amount vault-id current-day)))
      (asserts! (<= (+ today-withdrawn amount) DAILY_WITHDRAWAL_LIMIT) ERR_WITHDRAWAL_LIMIT_EXCEEDED)
      
      (let ((request-id (+ (var-get withdrawal-request-counter) u1)))
        (var-set withdrawal-request-counter request-id)
        (map-set withdrawal-requests request-id {
          vault-id: vault-id,
          requester: tx-sender,
          recipient: recipient,
          amount: amount,
          reason: reason,
          status: (get pending WITHDRAWAL_STATUS),
          signatures-count: u0,
          requested-at: stacks-block-height,
          completed-at: none
        })
        (ok request-id)))))

(define-public (sign-withdrawal (request-id uint) (approved bool))
  (let ((request (unwrap! (get-withdrawal-request request-id) ERR_NOT_FOUND))
        (vault (unwrap! (get-vault (get vault-id request)) ERR_NOT_FOUND)))
    (asserts! (is-vault-signatory (get vault-id request)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status request) (get pending WITHDRAWAL_STATUS)) ERR_INVALID_STATE)
    (asserts! (is-none (map-get? withdrawal-signatures {request-id: request-id, signatory: tx-sender})) ERR_DUPLICATE_ENTRY)
    
    (map-set withdrawal-signatures {request-id: request-id, signatory: tx-sender} {
      approved: approved,
      signature-date: stacks-block-height
    })
    
    ;; Update request signature count
    (map-set withdrawal-requests request-id (merge request {
      signatures-count: (+ (get signatures-count request) u1)
    }))
    
    ;; Check if threshold met
    (if (>= (+ (get signatures-count request) u1) (get min-required-signatures vault))
      (map-set withdrawal-requests request-id (merge request {
        status: (if approved (get approved WITHDRAWAL_STATUS) (get rejected WITHDRAWAL_STATUS))
      }))
      false)
    
    (ok true)))

(define-public (execute-withdrawal (request-id uint))
  (let ((request (unwrap! (get-withdrawal-request request-id) ERR_NOT_FOUND))
        (vault (unwrap! (get-vault (get vault-id request)) ERR_NOT_FOUND)))
    (asserts! (is-vault-owner (get vault-id request)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status request) (get approved WITHDRAWAL_STATUS)) ERR_INVALID_STATE)
    
    ;; Release funds
    (try! (as-contract (stx-transfer? (get amount request) tx-sender (get recipient request))))
    
    ;; Update tracking
    (let ((current-day (get-current-day)))
      (match (map-get? daily-withdrawal-tracking {vault-id: (get vault-id request), day: current-day})
        tracking (map-set daily-withdrawal-tracking {vault-id: (get vault-id request), day: current-day} (merge tracking {
          withdrawn-amount: (+ (get withdrawn-amount tracking) (get amount request))
        }))
        (map-set daily-withdrawal-tracking {vault-id: (get vault-id request), day: current-day} {
          withdrawn-amount: (get amount request)
        })))
    
    ;; Update vault
    (map-set custody-vaults (get vault-id request) (merge vault {
      current-balance: (- (get current-balance vault) (get amount request))
    }))
    
    ;; Update request
    (map-set withdrawal-requests request-id (merge request {
      status: (get completed WITHDRAWAL_STATUS),
      completed-at: (some stacks-block-height)
    }))
    
    (var-set total-locked-assets (- (var-get total-locked-assets) (get amount request)))
    (ok true)))

(define-public (lock-vault (vault-id uint))
  (begin
    (asserts! (is-vault-owner vault-id) ERR_UNAUTHORIZED)
    (let ((vault (unwrap! (get-vault vault-id) ERR_NOT_FOUND)))
      (map-set custody-vaults vault-id (merge vault {status: (get locked VAULT_STATUS)}))
      (ok true))))
