;; Tokra Smart Contract
;; Deposit STX into treasury vaults and receive vault certificates
;; Withdraw your funds after the maturity period ends

;; Constants
(define-constant TREASURY_ADMIN tx-sender)
(define-constant ERR_UNAUTHORIZED_ACCESS (err u100))
(define-constant ERR_INSUFFICIENT_HOLDINGS (err u101))
(define-constant ERR_VAULT_NOT_EXISTS (err u102))
(define-constant ERR_VAULT_NOT_MATURED (err u103))
(define-constant ERR_INVALID_CONTRIBUTION (err u104))
(define-constant ERR_INVALID_MATURITY (err u105))
(define-constant ERR_ALREADY_WITHDRAWN (err u106))

;; Minimum maturity period in blocks (approximately 1 day = 144 blocks)
(define-constant MIN_MATURITY_PERIOD u144)

;; Token trait implementation
(define-fungible-token vault-certificate)

;; Data Variables
(define-data-var token-name (string-ascii 32) "Vault Certificate")
(define-data-var token-symbol (string-ascii 10) "VCERT")
(define-data-var token-decimals uint u6)
(define-data-var total-supply uint u0)
(define-data-var vault-counter uint u0)

;; Data Maps
(define-map treasury-vaults
  { depositor: principal, vault-id: uint }
  {
    contribution: uint,
    created-block: uint,
    maturity-block: uint,
    is-withdrawn: bool
  }
)

(define-map depositor-vault-registry
  { depositor: principal }
  { vault-ids: (list 100 uint) }
)

;; Read-only functions
(define-read-only (get-name)
  (ok (var-get token-name))
)

(define-read-only (get-symbol)
  (ok (var-get token-symbol))
)

(define-read-only (get-decimals)
  (ok (var-get token-decimals))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply vault-certificate))
)

(define-read-only (get-balance (who principal))
  (ok (ft-get-balance vault-certificate who))
)

(define-read-only (get-vault-info (depositor principal) (vault-id uint))
  (map-get? treasury-vaults { depositor: depositor, vault-id: vault-id })
)

(define-read-only (get-depositor-vaults (depositor principal))
  (default-to 
    { vault-ids: (list) }
    (map-get? depositor-vault-registry { depositor: depositor })
  )
)

(define-read-only (get-current-block)
  (ok stacks-block-height)
)

(define-read-only (has-matured (depositor principal) (vault-id uint))
  (match (map-get? treasury-vaults { depositor: depositor, vault-id: vault-id })
    vault-info
    (and 
      (>= stacks-block-height (get maturity-block vault-info))
      (not (get is-withdrawn vault-info))
    )
    false
  )
)

(define-read-only (get-vault-counter)
  (var-get vault-counter)
)

;; Private functions
(define-private (track-vault-id (depositor principal) (vault-id uint))
  (let ((current-vaults (get vault-ids (get-depositor-vaults depositor))))
    (match (as-max-len? (append current-vaults vault-id) u100)
      new-vault-list (map-set depositor-vault-registry
                       { depositor: depositor }
                       { vault-ids: new-vault-list })
      (map-set depositor-vault-registry
        { depositor: depositor }
        { vault-ids: current-vaults })
    )
  )
)

;; Public functions
(define-public (transfer (amount uint) (from principal) (to principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq from tx-sender) (is-eq from TREASURY_ADMIN)) ERR_UNAUTHORIZED_ACCESS)
    (ft-transfer? vault-certificate amount from to)
  )
)

(define-public (create-vault (contribution uint) (maturity-period uint))
  (let (
    (vault-id (+ (var-get vault-counter) u1))
    (maturity-block (+ stacks-block-height maturity-period))
    (depositor tx-sender)
  )
    ;; Input validation
    (asserts! (> contribution u0) ERR_INVALID_CONTRIBUTION)
    (asserts! (>= maturity-period MIN_MATURITY_PERIOD) ERR_INVALID_MATURITY)
    (asserts! (>= (stx-get-balance depositor) contribution) ERR_INSUFFICIENT_HOLDINGS)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? contribution depositor (as-contract tx-sender)))
    
    ;; Mint Vault Certificate tokens to depositor
    (try! (ft-mint? vault-certificate contribution depositor))
    
    ;; Record the vault
    (map-set treasury-vaults
      { depositor: depositor, vault-id: vault-id }
      {
        contribution: contribution,
        created-block: stacks-block-height,
        maturity-block: maturity-block,
        is-withdrawn: false
      }
    )
    
    ;; Add vault ID to depositor's registry
    (track-vault-id depositor vault-id)
    
    ;; Update vault counter
    (var-set vault-counter vault-id)
    
    (ok { vault-id: vault-id, maturity-block: maturity-block })
  )
)

(define-public (withdraw-from-vault (vault-id uint))
  (let (
    (depositor tx-sender)
    (vault-key { depositor: depositor, vault-id: vault-id })
  )
    (match (map-get? treasury-vaults vault-key)
      vault-info
      (begin
        ;; Validate withdrawal conditions
        (asserts! (not (get is-withdrawn vault-info)) ERR_ALREADY_WITHDRAWN)
        (asserts! (>= stacks-block-height (get maturity-block vault-info)) ERR_VAULT_NOT_MATURED)
        (asserts! (>= (ft-get-balance vault-certificate depositor) (get contribution vault-info)) ERR_INSUFFICIENT_HOLDINGS)
        
        ;; Burn Vault Certificate tokens
        (try! (ft-burn? vault-certificate (get contribution vault-info) depositor))
        
        ;; Transfer STX back to depositor
        (try! (as-contract (stx-transfer? (get contribution vault-info) tx-sender depositor)))
        
        ;; Mark as withdrawn
        (map-set treasury-vaults
          vault-key
          (merge vault-info { is-withdrawn: true })
        )
        
        (ok (get contribution vault-info))
      )
      ERR_VAULT_NOT_EXISTS
    )
  )
)

(define-public (admin-withdraw (depositor principal) (vault-id uint))
  (let (
    (vault-key { depositor: depositor, vault-id: vault-id })
  )
    ;; Only treasury admin can perform admin withdrawal
    (asserts! (is-eq tx-sender TREASURY_ADMIN) ERR_UNAUTHORIZED_ACCESS)
    
    (match (map-get? treasury-vaults vault-key)
      vault-info
      (begin
        ;; Validate withdrawal conditions
        (asserts! (not (get is-withdrawn vault-info)) ERR_ALREADY_WITHDRAWN)
        (asserts! (>= (ft-get-balance vault-certificate depositor) (get contribution vault-info)) ERR_INSUFFICIENT_HOLDINGS)
        
        ;; Burn Vault Certificate tokens
        (try! (ft-burn? vault-certificate (get contribution vault-info) depositor))
        
        ;; Transfer STX back to depositor
        (try! (as-contract (stx-transfer? (get contribution vault-info) tx-sender depositor)))
        
        ;; Mark as withdrawn
        (map-set treasury-vaults
          vault-key
          (merge vault-info { is-withdrawn: true })
        )
        
        (ok (get contribution vault-info))
      )
      ERR_VAULT_NOT_EXISTS
    )
  )
)

;; Initialize contract
(print "TreasuryVault contract initialized successfully")