;; Verification Registry Contract
;; Identity verification, validator management, reputation scoring, and certification
;; Complementary to identity-core for trusted verification services

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u6001))
(define-constant ERR-VALIDATOR-NOT-FOUND (err u6002))
(define-constant ERR-VALIDATOR-EXISTS (err u6003))
(define-constant ERR-VERIFICATION-NOT-FOUND (err u6004))
(define-constant ERR-VERIFICATION-EXPIRED (err u6005))
(define-constant ERR-INVALID-SCORE (err u6006))
(define-constant ERR-INSUFFICIENT-STAKE (err u6007))
(define-constant ERR-CHALLENGE-FAILED (err u6008))
(define-constant ERR-INVALID-EVIDENCE (err u6009))
(define-constant ERR-VERIFICATION-PENDING (err u6010))
(define-constant ERR-DISPUTE-NOT-FOUND (err u6011))
(define-constant ERR-CERTIFICATION-INVALID (err u6012))

;; Verification Status
(define-constant VERIFICATION-STATUS-PENDING "pending")
(define-constant VERIFICATION-STATUS-VERIFIED "verified")
(define-constant VERIFICATION-STATUS-REJECTED "rejected")
(define-constant VERIFICATION-STATUS-CHALLENGED "challenged")
(define-constant VERIFICATION-STATUS-EXPIRED "expired")

;; Validator Tiers
(define-constant VALIDATOR-TIER-BRONZE "bronze")
(define-constant VALIDATOR-TIER-SILVER "silver")
(define-constant VALIDATOR-TIER-GOLD "gold")
(define-constant VALIDATOR-TIER-PLATINUM "platinum")

;; Verification Types
(define-constant VERIFICATION-TYPE-IDENTITY "identity")
(define-constant VERIFICATION-TYPE-CREDENTIAL "credential")
(define-constant VERIFICATION-TYPE-DOCUMENT "document")
(define-constant VERIFICATION-TYPE-BIOMETRIC "biometric")
(define-constant VERIFICATION-TYPE-ADDRESS "address")
(define-constant VERIFICATION-TYPE-EMPLOYMENT "employment")

;; Minimum Stakes (in microSTX)
(define-constant MIN-VALIDATOR-STAKE u100000000) ;; 100 STX
(define-constant MIN-VERIFICATION-FEE u1000000) ;; 1 STX

;; Data Variables
(define-data-var next-validator-id uint u1)
(define-data-var next-verification-id uint u1)
(define-data-var next-dispute-id uint u1)
(define-data-var next-certification-id uint u1)
(define-data-var total-validators uint u0)
(define-data-var total-verifications uint u0)
(define-data-var system-fee-rate uint u5) ;; 5% system fee
(define-data-var registry-paused bool false)

;; Data Maps

;; Validator Registry
(define-map validators
  { validator-id: uint }
  {
    operator: principal,
    name: (string-ascii 100),
    specialization: (string-ascii 50),
    tier: (string-ascii 20),
    stake-amount: uint,
    reputation-score: uint,
    total-verifications: uint,
    successful-verifications: uint,
    disputed-verifications: uint,
    registration-date: uint,
    last-activity: uint,
    active: bool,
    certification-level: uint
  }
)

;; Principal to Validator ID mapping
(define-map principal-to-validator
  { operator: principal }
  { validator-id: uint }
)

;; Verification Requests
(define-map verification-requests
  { verification-id: uint }
  {
    requester: principal,
    subject: principal,
    validator-id: uint,
    verification-type: (string-ascii 20),
    data-hash: (string-ascii 64),
    evidence-uri: (optional (string-ascii 200)),
    status: (string-ascii 20),
    result-hash: (optional (string-ascii 64)),
    confidence-score: (optional uint),
    fee-paid: uint,
    requested-at: uint,
    completed-at: (optional uint),
    expires-at: uint,
    metadata: (optional (string-ascii 500))
  }
)

;; Verification Results
(define-map verification-results
  { verification-id: uint }
  {
    verified: bool,
    verification-data: (string-ascii 1000),
    validator-notes: (optional (string-ascii 500)),
    evidence-hash: (optional (string-ascii 64)),
    risk-assessment: uint,
    compliance-flags: (list 10 (string-ascii 50)),
    timestamp: uint
  }
)

;; Dispute System
(define-map verification-disputes
  { dispute-id: uint }
  {
    verification-id: uint,
    challenger: principal,
    reason: (string-ascii 200),
    evidence-hash: (string-ascii 64),
    stake-amount: uint,
    status: (string-ascii 20),
    resolution: (optional (string-ascii 200)),
    created-at: uint,
    resolved-at: (optional uint),
    arbitrator: (optional principal)
  }
)

;; Validator Certifications
(define-map validator-certifications
  { certification-id: uint }
  {
    validator-id: uint,
    certification-type: (string-ascii 50),
    issuer: principal,
    credential-hash: (string-ascii 64),
    issued-at: uint,
    expires-at: uint,
    revoked: bool,
    verification-scope: (list 10 (string-ascii 30))
  }
)

;; Reputation Tracking
(define-map reputation-history
  { validator-id: uint, period: uint }
  {
    period-start: uint,
    verifications-count: uint,
    success-rate: uint,
    dispute-rate: uint,
    average-confidence: uint,
    reputation-change: int
  }
)

;; Verification Templates
(define-map verification-templates
  { template-id: uint }
  {
    name: (string-ascii 100),
    verification-type: (string-ascii 20),
    required-evidence: (string-ascii 500),
    validation-criteria: (string-ascii 1000),
    fee-structure: uint,
    processing-time: uint,
    created-by: principal
  }
)

;; Private Functions

(define-private (is-contract-owner (caller principal))
  (is-eq caller CONTRACT-OWNER)
)

(define-private (is-validator (operator principal))
  (is-some (map-get? principal-to-validator {operator: operator}))
)

(define-private (get-validator-id (operator principal))
  (get validator-id (unwrap-panic (map-get? principal-to-validator {operator: operator})))
)

(define-private (is-validator-active (validator-id uint))
  (match (map-get? validators {validator-id: validator-id})
    validator-data
    (get active validator-data)
    false
  )
)

(define-private (calculate-reputation-score (successful uint) (total uint) (disputed uint))
  (if (> total u0)
    (let (
      (success-rate (/ (* successful u100) total))
      (dispute-penalty-raw (* disputed u10))
      (dispute-penalty (if (> dispute-penalty-raw u50) u50 dispute-penalty-raw))
    )
      (if (>= success-rate dispute-penalty)
        (- success-rate dispute-penalty)
        u0
      )
    )
    u50 ;; Default score for new validators
  )
)

(define-private (get-tier-from-reputation (reputation uint))
  (if (>= reputation u90)
    VALIDATOR-TIER-PLATINUM
    (if (>= reputation u75)
      VALIDATOR-TIER-GOLD
      (if (>= reputation u60)
        VALIDATOR-TIER-SILVER
        VALIDATOR-TIER-BRONZE
      )
    )
  )
)

(define-private (calculate-verification-fee (verification-type (string-ascii 20)) (validator-tier (string-ascii 20)))
  (let (
    (base-fee MIN-VERIFICATION-FEE)
    (type-multiplier
      (if (is-eq verification-type VERIFICATION-TYPE-BIOMETRIC)
        u5
        (if (is-eq verification-type VERIFICATION-TYPE-DOCUMENT)
          u3
          (if (is-eq verification-type VERIFICATION-TYPE-EMPLOYMENT)
            u4
            u2
          )
        )
      )
    )
    (tier-multiplier
      (if (is-eq validator-tier VALIDATOR-TIER-PLATINUM)
        u3
        (if (is-eq validator-tier VALIDATOR-TIER-GOLD)
          u2
          u1
        )
      )
    )
  )
    (* base-fee type-multiplier tier-multiplier)
  )
)

;; Public Functions

;; Validator Management

(define-public (register-validator (name (string-ascii 100)) (specialization (string-ascii 50)))
  (let ((validator-id (var-get next-validator-id)))
    (if (is-validator tx-sender)
      (err ERR-VALIDATOR-EXISTS)
      (if (var-get registry-paused)
        (err ERR-INVALID-SCORE)
        (if (> (stx-get-balance tx-sender) MIN-VALIDATOR-STAKE)
          (match (stx-transfer? MIN-VALIDATOR-STAKE tx-sender (as-contract tx-sender))
            transfer-success
            (begin
              (map-set validators
                {validator-id: validator-id}
                {
                  operator: tx-sender,
                  name: name,
                  specialization: specialization,
                  tier: VALIDATOR-TIER-BRONZE,
                  stake-amount: MIN-VALIDATOR-STAKE,
                  reputation-score: u50,
                  total-verifications: u0,
                  successful-verifications: u0,
                  disputed-verifications: u0,
                  registration-date: stacks-block-height,
                  last-activity: stacks-block-height,
                  active: true,
                  certification-level: u0
                }
              )
              (map-set principal-to-validator
                {operator: tx-sender}
                {validator-id: validator-id}
              )
              (var-set next-validator-id (+ validator-id u1))
              (var-set total-validators (+ (var-get total-validators) u1))
              (ok validator-id)
            )
            transfer-error (err ERR-INSUFFICIENT-STAKE)
          )
          (err ERR-INSUFFICIENT-STAKE)
        )
      )
    )
  )
)

(define-public (stake-additional (amount uint))
  (match (map-get? principal-to-validator {operator: tx-sender})
    validator-mapping
    (let ((validator-id (get validator-id validator-mapping)))
      (match (map-get? validators {validator-id: validator-id})
        validator-data
        (match (stx-transfer? amount tx-sender (as-contract tx-sender))
          transfer-success
          (begin
            (map-set validators
              {validator-id: validator-id}
              (merge validator-data {
                stake-amount: (+ (get stake-amount validator-data) amount)
              })
            )
            (ok true)
          )
          transfer-error (err ERR-INSUFFICIENT-STAKE)
        )
        (err ERR-VALIDATOR-NOT-FOUND)
      )
    )
    (err ERR-VALIDATOR-NOT-FOUND)
  )
)

;; Verification Services

(define-public (request-verification
  (subject principal)
  (validator-id uint)
  (verification-type (string-ascii 20))
  (data-hash (string-ascii 64))
  (evidence-uri (optional (string-ascii 200)))
)
  (let (
    (verification-id (var-get next-verification-id))
    (validator-data (unwrap! (map-get? validators {validator-id: validator-id}) (err ERR-VALIDATOR-NOT-FOUND)))
    (fee (calculate-verification-fee verification-type (get tier validator-data)))
  )
    (if (and
          (is-validator-active validator-id)
          (>= (stx-get-balance tx-sender) fee)
        )
      (match (stx-transfer? fee tx-sender (as-contract tx-sender))
        transfer-success
        (begin
          (map-set verification-requests
            {verification-id: verification-id}
            {
              requester: tx-sender,
              subject: subject,
              validator-id: validator-id,
              verification-type: verification-type,
              data-hash: data-hash,
              evidence-uri: evidence-uri,
              status: VERIFICATION-STATUS-PENDING,
              result-hash: none,
              confidence-score: none,
              fee-paid: fee,
              requested-at: stacks-block-height,
              completed-at: none,
              expires-at: (+ stacks-block-height u1440), ;; ~1 week
              metadata: none
            }
          )
          (var-set next-verification-id (+ verification-id u1))
          (var-set total-verifications (+ (var-get total-verifications) u1))
          (ok verification-id)
        )
        transfer-error (err ERR-INSUFFICIENT-STAKE)
      )
      (err ERR-INSUFFICIENT-STAKE)
    )
  )
)

(define-public (complete-verification
  (verification-id uint)
  (verified bool)
  (verification-data (string-ascii 1000))
  (confidence-score uint)
  (risk-assessment uint)
  (validator-notes (optional (string-ascii 500)))
)
  (let (
    (request-data (unwrap! (map-get? verification-requests {verification-id: verification-id}) (err ERR-VERIFICATION-NOT-FOUND)))
    (validator-id (get validator-id request-data))
  )
    (if (and
          (is-eq (get validator-id request-data) (get-validator-id tx-sender))
          (is-eq (get status request-data) VERIFICATION-STATUS-PENDING)
          (<= confidence-score u100)
          (<= risk-assessment u100)
        )
      (begin
        ;; Update verification request
        (map-set verification-requests
          {verification-id: verification-id}
          (merge request-data {
            status: (if verified VERIFICATION-STATUS-VERIFIED VERIFICATION-STATUS-REJECTED),
            confidence-score: (some confidence-score),
            completed-at: (some stacks-block-height)
          })
        )
        ;; Store verification results
        (map-set verification-results
          {verification-id: verification-id}
          {
            verified: verified,
            verification-data: verification-data,
            validator-notes: validator-notes,
            evidence-hash: none,
            risk-assessment: risk-assessment,
            compliance-flags: (list),
            timestamp: stacks-block-height
          }
        )
        ;; Update validator stats
        (update-validator-stats validator-id verified)
        (ok true)
      )
      (err ERR-NOT-AUTHORIZED)
    )
  )
)

;; Dispute System

(define-public (challenge-verification (verification-id uint) (reason (string-ascii 200)) (evidence-hash (string-ascii 64)))
  (let (
    (dispute-id (var-get next-dispute-id))
    (stake-amount (* MIN-VERIFICATION-FEE u5)) ;; 5x verification fee
    (request-data (unwrap! (map-get? verification-requests {verification-id: verification-id}) (err ERR-VERIFICATION-NOT-FOUND)))
  )
    (if (and
          (is-eq (get status request-data) VERIFICATION-STATUS-VERIFIED)
          (>= (stx-get-balance tx-sender) stake-amount)
          (not (is-eq tx-sender (get requester request-data)))
        )
      (match (stx-transfer? stake-amount tx-sender (as-contract tx-sender))
        transfer-success
        (begin
          (map-set verification-disputes
            {dispute-id: dispute-id}
            {
              verification-id: verification-id,
              challenger: tx-sender,
              reason: reason,
              evidence-hash: evidence-hash,
              stake-amount: stake-amount,
              status: "pending",
              resolution: none,
              created-at: stacks-block-height,
              resolved-at: none,
              arbitrator: none
            }
          )
          ;; Update verification status
          (map-set verification-requests
            {verification-id: verification-id}
            (merge request-data {status: VERIFICATION-STATUS-CHALLENGED})
          )
          (var-set next-dispute-id (+ dispute-id u1))
          (ok dispute-id)
        )
        transfer-error (err ERR-INSUFFICIENT-STAKE)
      )
      (err ERR-INSUFFICIENT-STAKE)
    )
  )
)

;; Certification System

(define-public (issue-certification
  (validator-id uint)
  (certification-type (string-ascii 50))
  (credential-hash (string-ascii 64))
  (expires-at uint)
  (verification-scope (list 10 (string-ascii 30)))
)
  (let ((certification-id (var-get next-certification-id)))
    (if (and
          (is-contract-owner tx-sender)
          (is-some (map-get? validators {validator-id: validator-id}))
        )
      (begin
        (map-set validator-certifications
          {certification-id: certification-id}
          {
            validator-id: validator-id,
            certification-type: certification-type,
            issuer: tx-sender,
            credential-hash: credential-hash,
            issued-at: stacks-block-height,
            expires-at: expires-at,
            revoked: false,
            verification-scope: verification-scope
          }
        )
        (var-set next-certification-id (+ certification-id u1))
        (ok certification-id)
      )
      (err ERR-NOT-AUTHORIZED)
    )
  )
)

;; Administrative Functions

(define-public (pause-registry)
  (if (is-contract-owner tx-sender)
    (begin
      (var-set registry-paused true)
      (ok true)
    )
    (err ERR-NOT-AUTHORIZED)
  )
)

(define-public (resume-registry)
  (if (is-contract-owner tx-sender)
    (begin
      (var-set registry-paused false)
      (ok true)
    )
    (err ERR-NOT-AUTHORIZED)
  )
)

;; Private Helper Functions

(define-private (update-validator-stats (validator-id uint) (successful bool))
  (match (map-get? validators {validator-id: validator-id})
    validator-data
    (let (
      (new-total (+ (get total-verifications validator-data) u1))
      (new-successful (if successful (+ (get successful-verifications validator-data) u1) (get successful-verifications validator-data)))
      (new-reputation (calculate-reputation-score new-successful new-total (get disputed-verifications validator-data)))
      (new-tier (get-tier-from-reputation new-reputation))
    )
      (map-set validators
        {validator-id: validator-id}
        (merge validator-data {
          total-verifications: new-total,
          successful-verifications: new-successful,
          reputation-score: new-reputation,
          tier: new-tier,
          last-activity: stacks-block-height
        })
      )
      true
    )
    false
  )
)

;; Read-only Functions

(define-read-only (get-validator (validator-id uint))
  (map-get? validators {validator-id: validator-id})
)

(define-read-only (get-validator-by-operator (operator principal))
  (match (map-get? principal-to-validator {operator: operator})
    mapping
    (map-get? validators {validator-id: (get validator-id mapping)})
    none
  )
)

(define-read-only (get-verification-request (verification-id uint))
  (map-get? verification-requests {verification-id: verification-id})
)

(define-read-only (get-verification-result (verification-id uint))
  (map-get? verification-results {verification-id: verification-id})
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? verification-disputes {dispute-id: dispute-id})
)

(define-read-only (get-certification (certification-id uint))
  (map-get? validator-certifications {certification-id: certification-id})
)

(define-read-only (get-registry-stats)
  {
    total-validators: (var-get total-validators),
    total-verifications: (var-get total-verifications),
    registry-paused: (var-get registry-paused),
    system-fee-rate: (var-get system-fee-rate)
  }
)

(define-read-only (calculate-fee (verification-type (string-ascii 20)) (validator-id uint))
  (match (map-get? validators {validator-id: validator-id})
    validator-data
    (some (calculate-verification-fee verification-type (get tier validator-data)))
    none
  )
)

