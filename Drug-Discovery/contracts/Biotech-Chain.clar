;; Pharmaceutical Development Lifecycle Tracker Smart Contract
;; 
;; A comprehensive blockchain-based system for managing pharmaceutical drug development
;; from discovery through market approval. This contract provides transparent tracking of
;; clinical trials, research verification, investment management, and regulatory compliance
;; throughout the entire drug development pipeline. It ensures immutable record-keeping
;; and multi-stakeholder accountability across all development phases.

;; Error constants for access control and authorization failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-ADDRESS (err u109))

;; Error constants for data validation and entity existence
(define-constant ERR-DRUG-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PHASE (err u102))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-INVALID-PARAMETERS (err u108))

;; Error constants for state transitions and business logic
(define-constant ERR-INSUFFICIENT-FUNDS (err u103))
(define-constant ERR-INVALID-TRANSITION (err u105))
(define-constant ERR-APPROVAL-REQUIRED (err u106))
(define-constant ERR-TRIAL-ACTIVE (err u107))

;; Contract deployment authority principal
(define-constant contract-deployer tx-sender)

;; Drug development phase constants representing the seven-stage pipeline
(define-constant phase-discovery u0)
(define-constant phase-preclinical u1)
(define-constant phase-clinical-one u2)
(define-constant phase-clinical-two u3)
(define-constant phase-clinical-three u4)
(define-constant phase-regulatory-review u5)
(define-constant phase-market-approved u6)

;; Clinical trial lifecycle status constants
(define-constant trial-status-planned u0)
(define-constant trial-status-active u1)
(define-constant trial-status-completed u2)
(define-constant trial-status-suspended u3)
(define-constant trial-status-terminated u4)

;; System-wide operational limits and constraints
(define-constant maximum-patent-duration-blocks u5256000)
(define-constant maximum-trial-participants u100000)
(define-constant maximum-investment-amount u1000000000000)
(define-constant minimum-string-length u1)

;; Primary storage map for drug compound records with complete development metadata
(define-map pharmaceutical-compounds
  { compound-id: uint }
  {
    compound-name: (string-ascii 100),
    principal-investigator: principal,
    development-phase: uint,
    accumulated-funding: uint,
    patent-expiration-block: uint,
    regulatory-approved: bool,
    registration-block: uint
  }
)

;; Storage map for clinical trial records tracking all trial phases and outcomes
(define-map clinical-trials
  { trial-id: uint }
  {
    compound-id: uint,
    trial-phase: uint,
    enrolled-participants: uint,
    trial-status: uint,
    initiation-block: uint,
    completion-block: (optional uint),
    trial-results: (optional (string-ascii 500)),
    allocated-budget: uint
  }
)

;; Storage map for research data submissions with cryptographic verification
(define-map research-submissions
  { submission-id: uint }
  {
    compound-id: uint,
    submitting-researcher: principal,
    content-hash: (buff 32),
    submission-block: uint,
    verification-status: bool
  }
)

;; Storage map for investment transactions and funding round tracking
(define-map investment-rounds
  { investment-id: uint }
  {
    compound-id: uint,
    investment-amount: uint,
    investor-principal: principal,
    development-phase-at-investment: uint,
    investment-block: uint
  }
)

;; Storage map for regulatory submissions and approval tracking
(define-map regulatory-submissions
  { regulatory-id: uint }
  {
    compound-id: uint,
    submission-category: (string-ascii 50),
    submission-block: uint,
    approval-status: bool,
    reviewing-authority: principal
  }
)

;; Auto-incrementing sequence generators for unique identifier assignment
(define-data-var next-compound-id uint u0)
(define-data-var next-trial-id uint u0)
(define-data-var next-submission-id uint u0)
(define-data-var next-investment-id uint u0)
(define-data-var next-regulatory-id uint u0)

;; Access control registries for role-based permissions
(define-map authorized-researchers principal bool)
(define-map authorized-regulators principal bool)

;; Initialize contract deployer with full administrative privileges
(map-set authorized-researchers contract-deployer true)
(map-set authorized-regulators contract-deployer true)

;; Validates that a principal address is not the burn address
(define-private (validate-principal-address (address principal))
  (not (is-eq address 'SP000000000000000000002Q6VF78))
)

;; Validates that a string has non-zero length
(define-private (validate-name-string (name (string-ascii 100)))
  (> (len name) u0)
)

;; Validates regulatory category string is not empty
(define-private (validate-category-string (category (string-ascii 50)))
  (> (len category) u0)
)

;; Validates development phase is within the seven-stage range
(define-private (validate-development-phase (phase uint))
  (and (>= phase phase-discovery) (<= phase phase-market-approved))
)

;; Validates clinical trial phase is within clinical stages only
(define-private (validate-clinical-phase (phase uint))
  (and (>= phase phase-clinical-one) (<= phase phase-clinical-three))
)

;; Validates patent duration does not exceed maximum allowed blocks
(define-private (validate-patent-duration (duration-blocks uint))
  (and (> duration-blocks u0) (<= duration-blocks maximum-patent-duration-blocks))
)

;; Validates participant count is within trial capacity limits
(define-private (validate-participant-count (count uint))
  (and (> count u0) (<= count maximum-trial-participants))
)

;; Validates monetary amount is positive and within system limits
(define-private (validate-funding-amount (amount uint))
  (and (> amount u0) (<= amount maximum-investment-amount))
)

;; Validates compound ID exists within registered range
(define-private (validate-compound-id (compound-id uint))
  (and (> compound-id u0) (<= compound-id (var-get next-compound-id)))
)

;; Validates trial ID exists within registered range
(define-private (validate-trial-id (trial-id uint))
  (and (> trial-id u0) (<= trial-id (var-get next-trial-id)))
)

;; Validates research submission ID exists within registered range
(define-private (validate-submission-id (submission-id uint))
  (and (> submission-id u0) (<= submission-id (var-get next-submission-id)))
)

;; Validates regulatory submission ID exists within registered range
(define-private (validate-regulatory-id (regulatory-id uint))
  (and (> regulatory-id u0) (<= regulatory-id (var-get next-regulatory-id)))
)

;; Validates cryptographic hash is not the zero hash
(define-private (validate-content-hash (hash (buff 32)))
  (not (is-eq hash 0x0000000000000000000000000000000000000000000000000000000000000000))
)

;; Grants researcher authorization to specified principal
(define-public (grant-researcher-authorization (researcher-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-deployer) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-principal-address researcher-address) ERR-INVALID-ADDRESS)
    (ok (map-set authorized-researchers researcher-address true))
  )
)

;; Grants regulatory authority authorization to specified principal
(define-public (grant-regulator-authorization (regulator-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-deployer) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-principal-address regulator-address) ERR-INVALID-ADDRESS)
    (ok (map-set authorized-regulators regulator-address true))
  )
)

;; Verifies if principal has active researcher authorization
(define-private (check-researcher-authorization (researcher-address principal))
  (default-to false (map-get? authorized-researchers researcher-address))
)

;; Verifies if principal has active regulatory authority authorization
(define-private (check-regulator-authorization (regulator-address principal))
  (default-to false (map-get? authorized-regulators regulator-address))
)

;; Registers new pharmaceutical compound in development pipeline
(define-public (register-pharmaceutical-compound (compound-name (string-ascii 100)) (patent-duration-blocks uint))
  (let
    (
      (new-compound-id (+ (var-get next-compound-id) u1))
      (current-block-height block-height)
    )
    (asserts! (check-researcher-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-name-string compound-name) ERR-INVALID-PARAMETERS)
    (asserts! (validate-patent-duration patent-duration-blocks) ERR-INVALID-PARAMETERS)
    (asserts! (is-none (map-get? pharmaceutical-compounds { compound-id: new-compound-id })) ERR-ALREADY-EXISTS)
    
    (map-set pharmaceutical-compounds
      { compound-id: new-compound-id }
      {
        compound-name: compound-name,
        principal-investigator: tx-sender,
        development-phase: phase-discovery,
        accumulated-funding: u0,
        patent-expiration-block: (+ current-block-height patent-duration-blocks),
        regulatory-approved: false,
        registration-block: current-block-height
      }
    )
    (var-set next-compound-id new-compound-id)
    (ok new-compound-id)
  )
)

;; Submits research data with cryptographic hash for integrity verification
(define-public (submit-research-data (compound-id uint) (data-hash (buff 32)))
  (let
    (
      (new-submission-id (+ (var-get next-submission-id) u1))
      (compound-record (unwrap! (map-get? pharmaceutical-compounds { compound-id: compound-id }) ERR-DRUG-NOT-FOUND))
    )
    (asserts! (check-researcher-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-compound-id compound-id) ERR-INVALID-PARAMETERS)
    (asserts! (validate-content-hash data-hash) ERR-INVALID-PARAMETERS)
    
    (map-set research-submissions
      { submission-id: new-submission-id }
      {
        compound-id: compound-id,
        submitting-researcher: tx-sender,
        content-hash: data-hash,
        submission-block: block-height,
        verification-status: false
      }
    )
    (var-set next-submission-id new-submission-id)
    (ok new-submission-id)
  )
)

;; Verifies research data submission after peer review process
(define-public (verify-research-submission (submission-id uint))
  (let
    (
      (submission-record (unwrap! (map-get? research-submissions { submission-id: submission-id }) ERR-DRUG-NOT-FOUND))
    )
    (asserts! (check-researcher-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-submission-id submission-id) ERR-INVALID-PARAMETERS)
    (asserts! (not (get verification-status submission-record)) ERR-INVALID-TRANSITION)
    
    (map-set research-submissions
      { submission-id: submission-id }
      (merge submission-record { verification-status: true })
    )
    (ok true)
  )
)

;; Initiates new clinical trial for pharmaceutical compound
(define-public (initiate-clinical-trial (compound-id uint) (trial-phase uint) (participant-count uint) (trial-budget uint))
  (let
    (
      (new-trial-id (+ (var-get next-trial-id) u1))
      (compound-record (unwrap! (map-get? pharmaceutical-compounds { compound-id: compound-id }) ERR-DRUG-NOT-FOUND))
    )
    (asserts! (check-researcher-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get principal-investigator compound-record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-compound-id compound-id) ERR-INVALID-PARAMETERS)
    (asserts! (validate-clinical-phase trial-phase) ERR-INVALID-PHASE)
    (asserts! (validate-participant-count participant-count) ERR-INVALID-PARAMETERS)
    (asserts! (validate-funding-amount trial-budget) ERR-INVALID-PARAMETERS)
    (asserts! (>= (get accumulated-funding compound-record) trial-budget) ERR-INSUFFICIENT-FUNDS)
    
    (map-set clinical-trials
      { trial-id: new-trial-id }
      {
        compound-id: compound-id,
        trial-phase: trial-phase,
        enrolled-participants: participant-count,
        trial-status: trial-status-active,
        initiation-block: block-height,
        completion-block: none,
        trial-results: none,
        allocated-budget: trial-budget
      }
    )
    (var-set next-trial-id new-trial-id)
    (ok new-trial-id)
  )
)

;; Completes clinical trial and records final results
(define-public (finalize-clinical-trial (trial-id uint) (results-summary (string-ascii 500)))
  (let
    (
      (trial-record (unwrap! (map-get? clinical-trials { trial-id: trial-id }) ERR-DRUG-NOT-FOUND))
      (compound-record (unwrap! (map-get? pharmaceutical-compounds { compound-id: (get compound-id trial-record) }) ERR-DRUG-NOT-FOUND))
    )
    (asserts! (check-researcher-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get principal-investigator compound-record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-trial-id trial-id) ERR-INVALID-PARAMETERS)
    (asserts! (> (len results-summary) u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-eq (get trial-status trial-record) trial-status-active) ERR-INVALID-TRANSITION)
    
    (map-set clinical-trials
      { trial-id: trial-id }
      (merge trial-record {
        trial-status: trial-status-completed,
        completion-block: (some block-height),
        trial-results: (some results-summary)
      })
    )
    (ok true)
  )
)

;; Records investment contribution for pharmaceutical development
(define-public (record-investment-contribution (compound-id uint) (contribution-amount uint))
  (let
    (
      (new-investment-id (+ (var-get next-investment-id) u1))
      (compound-record (unwrap! (map-get? pharmaceutical-compounds { compound-id: compound-id }) ERR-DRUG-NOT-FOUND))
    )
    (asserts! (validate-compound-id compound-id) ERR-INVALID-PARAMETERS)
    (asserts! (validate-funding-amount contribution-amount) ERR-INVALID-PARAMETERS)
    
    (map-set investment-rounds
      { investment-id: new-investment-id }
      {
        compound-id: compound-id,
        investment-amount: contribution-amount,
        investor-principal: tx-sender,
        development-phase-at-investment: (get development-phase compound-record),
        investment-block: block-height
      }
    )
    
    (map-set pharmaceutical-compounds
      { compound-id: compound-id }
      (merge compound-record {
        accumulated-funding: (+ (get accumulated-funding compound-record) contribution-amount)
      })
    )
    
    (var-set next-investment-id new-investment-id)
    (ok new-investment-id)
  )
)

;; Advances pharmaceutical compound to next development phase
(define-public (progress-development-phase (compound-id uint))
  (let
    (
      (compound-record (unwrap! (map-get? pharmaceutical-compounds { compound-id: compound-id }) ERR-DRUG-NOT-FOUND))
      (current-phase (get development-phase compound-record))
      (next-phase (+ current-phase u1))
    )
    (asserts! (check-researcher-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get principal-investigator compound-record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-compound-id compound-id) ERR-INVALID-PARAMETERS)
    (asserts! (<= next-phase phase-market-approved) ERR-INVALID-PHASE)
    
    (map-set pharmaceutical-compounds
      { compound-id: compound-id }
      (merge compound-record { development-phase: next-phase })
    )
    (ok next-phase)
  )
)

;; Submits pharmaceutical compound for regulatory approval review
(define-public (submit-regulatory-application (compound-id uint) (application-category (string-ascii 50)))
  (let
    (
      (new-regulatory-id (+ (var-get next-regulatory-id) u1))
      (compound-record (unwrap! (map-get? pharmaceutical-compounds { compound-id: compound-id }) ERR-DRUG-NOT-FOUND))
    )
    (asserts! (check-researcher-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get principal-investigator compound-record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-compound-id compound-id) ERR-INVALID-PARAMETERS)
    (asserts! (validate-category-string application-category) ERR-INVALID-PARAMETERS)
    (asserts! (>= (get development-phase compound-record) phase-regulatory-review) ERR-INVALID-PHASE)
    
    (map-set regulatory-submissions
      { regulatory-id: new-regulatory-id }
      {
        compound-id: compound-id,
        submission-category: application-category,
        submission-block: block-height,
        approval-status: false,
        reviewing-authority: tx-sender
      }
    )
    (var-set next-regulatory-id new-regulatory-id)
    (ok new-regulatory-id)
  )
)

;; Approves regulatory submission and updates compound approval status
(define-public (approve-regulatory-submission (regulatory-id uint))
  (let
    (
      (regulatory-record (unwrap! (map-get? regulatory-submissions { regulatory-id: regulatory-id }) ERR-DRUG-NOT-FOUND))
      (compound-record (unwrap! (map-get? pharmaceutical-compounds { compound-id: (get compound-id regulatory-record) }) ERR-DRUG-NOT-FOUND))
    )
    (asserts! (check-regulator-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-regulatory-id regulatory-id) ERR-INVALID-PARAMETERS)
    (asserts! (not (get approval-status regulatory-record)) ERR-INVALID-TRANSITION)
    
    (map-set regulatory-submissions
      { regulatory-id: regulatory-id }
      (merge regulatory-record {
        approval-status: true,
        reviewing-authority: tx-sender
      })
    )
    
    (map-set pharmaceutical-compounds
      { compound-id: (get compound-id regulatory-record) }
      (merge compound-record {
        regulatory-approved: true,
        development-phase: phase-market-approved
      })
    )
    (ok true)
  )
)

;; Retrieves complete pharmaceutical compound information by identifier
(define-read-only (get-compound-details (compound-id uint))
  (map-get? pharmaceutical-compounds { compound-id: compound-id })
)

;; Retrieves complete clinical trial information by identifier
(define-read-only (get-trial-details (trial-id uint))
  (map-get? clinical-trials { trial-id: trial-id })
)

;; Retrieves research submission information by identifier
(define-read-only (get-research-details (submission-id uint))
  (map-get? research-submissions { submission-id: submission-id })
)

;; Retrieves investment round information by identifier
(define-read-only (get-investment-details (investment-id uint))
  (map-get? investment-rounds { investment-id: investment-id })
)

;; Retrieves regulatory submission information by identifier
(define-read-only (get-regulatory-details (regulatory-id uint))
  (map-get? regulatory-submissions { regulatory-id: regulatory-id })
)

;; Returns total count of registered pharmaceutical compounds
(define-read-only (get-total-compound-count)
  (var-get next-compound-id)
)

;; Returns total count of initiated clinical trials
(define-read-only (get-total-trial-count)
  (var-get next-trial-id)
)

;; Checks if pharmaceutical compound has received regulatory approval
(define-read-only (check-approval-status (compound-id uint))
  (match (map-get? pharmaceutical-compounds { compound-id: compound-id })
    compound-record (get regulatory-approved compound-record)
    false
  )
)

;; Retrieves current development phase for pharmaceutical compound
(define-read-only (get-current-development-phase (compound-id uint))
  (match (map-get? pharmaceutical-compounds { compound-id: compound-id })
    compound-record (some (get development-phase compound-record))
    none
  )
)

;; Retrieves total accumulated funding for pharmaceutical compound
(define-read-only (get-total-funding (compound-id uint))
  (match (map-get? pharmaceutical-compounds { compound-id: compound-id })
    compound-record (some (get accumulated-funding compound-record))
    none
  )
)