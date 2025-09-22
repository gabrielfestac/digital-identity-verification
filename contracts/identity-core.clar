;; Identity Core Contract
;; Digital identity creation, management, credentials, and privacy controls
;; Comprehensive framework for self-sovereign identity on Stacks blockchain

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u5001))
(define-constant ERR-IDENTITY-NOT-FOUND (err u5002))
(define-constant ERR-IDENTITY-EXISTS (err u5003))
(define-constant ERR-CREDENTIAL-NOT-FOUND (err u5004))
(define-constant ERR-CREDENTIAL-EXPIRED (err u5005))
(define-constant ERR-INVALID-SIGNATURE (err u5006))
(define-constant ERR-PRIVACY-VIOLATION (err u5007))
(define-constant ERR-RECOVERY-FAILED (err u5008))
(define-constant ERR-ATTESTATION-FAILED (err u5009))
(define-constant ERR-INVALID-CLAIM (err u5010))
(define-constant ERR-ACCESS-DENIED (err u5011))
(define-constant ERR-INVALID-METADATA (err u5012))

;; Identity Status
(define-constant IDENTITY-STATUS-ACTIVE "active")
(define-constant IDENTITY-STATUS-SUSPENDED "suspended")
(define-constant IDENTITY-STATUS-REVOKED "revoked")
(define-constant IDENTITY-STATUS-PENDING "pending")

;; Credential Types
(define-constant CREDENTIAL-TYPE-EDUCATION "education")
(define-constant CREDENTIAL-TYPE-EMPLOYMENT "employment")
(define-constant CREDENTIAL-TYPE-CERTIFICATION "certification")
(define-constant CREDENTIAL-TYPE-PERSONAL "personal")
(define-constant CREDENTIAL-TYPE-HEALTH "health")
(define-constant CREDENTIAL-TYPE-GOVERNMENT "government")

;; Privacy Levels
(define-constant PRIVACY-PUBLIC "public")
(define-constant PRIVACY-PRIVATE "private")
(define-constant PRIVACY-SELECTIVE "selective")
(define-constant PRIVACY-ANONYMOUS "anonymous")

;; Data Variables
(define-data-var next-identity-id uint u1)
(define-data-var next-credential-id uint u1)
(define-data-var next-attestation-id uint u1)
(define-data-var total-identities uint u0)
(define-data-var total-credentials uint u0)
(define-data-var system-paused bool false)

;; Data Maps

;; Digital Identities Registry
(define-map digital-identities
  { identity-id: uint }
  {
    owner: principal,
    did: (string-ascii 200), ;; Decentralized Identifier
    profile-hash: (string-ascii 64), ;; IPFS hash or similar
    public-key: (string-ascii 66), ;; Public key for verification
    status: (string-ascii 20),
    privacy-level: (string-ascii 20),
    created-at: uint,
    updated-at: uint,
    recovery-enabled: bool,
    metadata-uri: (optional (string-ascii 200))
  }
)

;; Principal to Identity ID mapping
(define-map principal-to-identity
  { owner: principal }
  { identity-id: uint }
)

;; Verifiable Credentials
(define-map verifiable-credentials
  { credential-id: uint }
  {
    identity-id: uint,
    issuer: principal,
    credential-type: (string-ascii 20),
    credential-hash: (string-ascii 64),
    subject: (string-ascii 200),
    claims: (string-ascii 1000),
    issued-at: uint,
    expires-at: (optional uint),
    revoked: bool,
    privacy-level: (string-ascii 20),
    verification-method: (string-ascii 100)
  }
)

;; Identity Credentials mapping
(define-map identity-credentials
  { identity-id: uint, credential-id: uint }
  { active: bool }
)

;; Identity Attestations
(define-map identity-attestations
  { attestation-id: uint }
  {
    identity-id: uint,
    attestor: principal,
    claim: (string-ascii 500),
    evidence-hash: (optional (string-ascii 64)),
    confidence-score: uint,
    attested-at: uint,
    expires-at: (optional uint),
    revoked: bool
  }
)

;; Privacy Settings
(define-map privacy-settings
  { identity-id: uint }
  {
    default-privacy: (string-ascii 20),
    data-sharing-consent: bool,
    analytics-consent: bool,
    marketing-consent: bool,
    research-consent: bool,
    retention-period: (optional uint)
  }
)

;; Identity Recovery
(define-map identity-recovery
  { identity-id: uint }
  {
    recovery-method: (string-ascii 50),
    backup-principals: (list 5 principal),
    recovery-threshold: uint,
    recovery-window: uint,
    last-recovery: (optional uint)
  }
)

;; Access Control
(define-map access-control
  { identity-id: uint, accessor: principal }
  {
    permission-level: (string-ascii 20),
    granted-at: uint,
    expires-at: (optional uint),
    granted-by: principal
  }
)

;; Credential Templates
(define-map credential-templates
  { template-id: uint }
  {
    name: (string-ascii 100),
    credential-type: (string-ascii 20),
    required-fields: (string-ascii 500),
    schema-uri: (optional (string-ascii 200)),
    created-by: principal
  }
)

;; Private Functions

(define-private (is-contract-owner (caller principal))
  (is-eq caller CONTRACT-OWNER)
)

(define-private (has-identity (owner principal))
  (is-some (map-get? principal-to-identity {owner: owner}))
)

(define-private (get-identity-id (owner principal))
  (get identity-id (unwrap-panic (map-get? principal-to-identity {owner: owner})))
)

(define-private (is-identity-owner (identity-id uint) (caller principal))
  (match (map-get? digital-identities {identity-id: identity-id})
    identity-data
    (is-eq (get owner identity-data) caller)
    false
  )
)

(define-private (is-credential-valid (credential-id uint))
  (match (map-get? verifiable-credentials {credential-id: credential-id})
    credential-data
    (and
      (not (get revoked credential-data))
      (match (get expires-at credential-data)
        expiry
        (> expiry stacks-block-height)
        true
      )
    )
    false
  )
)

(define-private (can-access-identity (identity-id uint) (accessor principal))
  (or
    (is-identity-owner identity-id accessor)
    (is-some (map-get? access-control {identity-id: identity-id, accessor: accessor}))
  )
)

;; Public Functions

;; Identity Management

(define-public (create-identity (did (string-ascii 200)) (public-key (string-ascii 66)) (profile-hash (string-ascii 64)) (privacy-level (string-ascii 20)))
  (let ((identity-id (var-get next-identity-id)))
    (if (and
          (not (has-identity tx-sender))
          (not (var-get system-paused))
          (or (is-eq privacy-level PRIVACY-PUBLIC)
              (is-eq privacy-level PRIVACY-PRIVATE)
              (is-eq privacy-level PRIVACY-SELECTIVE)
              (is-eq privacy-level PRIVACY-ANONYMOUS))
        )
      (begin
        (map-set digital-identities
          {identity-id: identity-id}
          {
            owner: tx-sender,
            did: did,
            profile-hash: profile-hash,
            public-key: public-key,
            status: IDENTITY-STATUS-ACTIVE,
            privacy-level: privacy-level,
            created-at: stacks-block-height,
            updated-at: stacks-block-height,
            recovery-enabled: false,
            metadata-uri: none
          }
        )
        (map-set principal-to-identity
          {owner: tx-sender}
          {identity-id: identity-id}
        )
        (map-set privacy-settings
          {identity-id: identity-id}
          {
            default-privacy: privacy-level,
            data-sharing-consent: false,
            analytics-consent: false,
            marketing-consent: false,
            research-consent: false,
            retention-period: none
          }
        )
        (var-set next-identity-id (+ identity-id u1))
        (var-set total-identities (+ (var-get total-identities) u1))
        (ok identity-id)
      )
      (err ERR-IDENTITY-EXISTS)
    )
  )
)

(define-public (update-identity (profile-hash (string-ascii 64)) (metadata-uri (optional (string-ascii 200))))
  (let ((identity-id (get-identity-id tx-sender)))
    (match (map-get? digital-identities {identity-id: identity-id})
      identity-data
      (begin
        (map-set digital-identities
          {identity-id: identity-id}
          (merge identity-data {
            profile-hash: profile-hash,
            metadata-uri: metadata-uri,
            updated-at: stacks-block-height
          })
        )
        (ok true)
      )
      (err ERR-IDENTITY-NOT-FOUND)
    )
  )
)

;; Credential Management

(define-public (issue-credential 
  (to-identity-id uint)
  (credential-type (string-ascii 20))
  (credential-hash (string-ascii 64))
  (subject (string-ascii 200))
  (claims (string-ascii 1000))
  (expires-at (optional uint))
  (privacy-level (string-ascii 20))
)
  (let ((credential-id (var-get next-credential-id)))
    (if (and
          (is-some (map-get? digital-identities {identity-id: to-identity-id}))
          (> (len credential-hash) u0)
        )
      (begin
        (map-set verifiable-credentials
          {credential-id: credential-id}
          {
            identity-id: to-identity-id,
            issuer: tx-sender,
            credential-type: credential-type,
            credential-hash: credential-hash,
            subject: subject,
            claims: claims,
            issued-at: stacks-block-height,
            expires-at: expires-at,
            revoked: false,
            privacy-level: privacy-level,
            verification-method: "digital-signature"
          }
        )
        (map-set identity-credentials
          {identity-id: to-identity-id, credential-id: credential-id}
          {active: true}
        )
        (var-set next-credential-id (+ credential-id u1))
        (var-set total-credentials (+ (var-get total-credentials) u1))
        (ok credential-id)
      )
      (err ERR-IDENTITY-NOT-FOUND)
    )
  )
)

(define-public (revoke-credential (credential-id uint))
  (match (map-get? verifiable-credentials {credential-id: credential-id})
    credential-data
    (if (is-eq (get issuer credential-data) tx-sender)
      (begin
        (map-set verifiable-credentials
          {credential-id: credential-id}
          (merge credential-data {revoked: true})
        )
        (ok true)
      )
      (err ERR-NOT-AUTHORIZED)
    )
    (err ERR-CREDENTIAL-NOT-FOUND)
  )
)

;; Attestation System

(define-public (create-attestation (identity-id uint) (claim (string-ascii 500)) (evidence-hash (optional (string-ascii 64))) (confidence-score uint) (expires-at (optional uint)))
  (let ((attestation-id (var-get next-attestation-id)))
    (if (and
          (is-some (map-get? digital-identities {identity-id: identity-id}))
          (<= confidence-score u100)
        )
      (begin
        (map-set identity-attestations
          {attestation-id: attestation-id}
          {
            identity-id: identity-id,
            attestor: tx-sender,
            claim: claim,
            evidence-hash: evidence-hash,
            confidence-score: confidence-score,
            attested-at: stacks-block-height,
            expires-at: expires-at,
            revoked: false
          }
        )
        (var-set next-attestation-id (+ attestation-id u1))
        (ok attestation-id)
      )
      (err ERR-IDENTITY-NOT-FOUND)
    )
  )
)

;; Privacy Controls

(define-public (update-privacy-settings (data-sharing bool) (analytics bool) (marketing bool) (research bool))
  (let ((identity-id (get-identity-id tx-sender)))
    (match (map-get? privacy-settings {identity-id: identity-id})
      current-settings
      (begin
        (map-set privacy-settings
          {identity-id: identity-id}
          (merge current-settings {
            data-sharing-consent: data-sharing,
            analytics-consent: analytics,
            marketing-consent: marketing,
            research-consent: research
          })
        )
        (ok true)
      )
      (err ERR-IDENTITY-NOT-FOUND)
    )
  )
)

;; Access Control

(define-public (grant-access (identity-id uint) (accessor principal) (permission-level (string-ascii 20)) (expires-at (optional uint)))
  (if (is-identity-owner identity-id tx-sender)
    (begin
      (map-set access-control
        {identity-id: identity-id, accessor: accessor}
        {
          permission-level: permission-level,
          granted-at: stacks-block-height,
          expires-at: expires-at,
          granted-by: tx-sender
        }
      )
      (ok true)
    )
    (err ERR-NOT-AUTHORIZED)
  )
)

(define-public (revoke-access (identity-id uint) (accessor principal))
  (if (is-identity-owner identity-id tx-sender)
    (begin
      (map-delete access-control {identity-id: identity-id, accessor: accessor})
      (ok true)
    )
    (err ERR-NOT-AUTHORIZED)
  )
)

;; Recovery System

(define-public (setup-recovery (backup-principals (list 5 principal)) (threshold uint))
  (let ((identity-id (get-identity-id tx-sender)))
    (if (and
          (<= threshold (len backup-principals))
          (> threshold u0)
        )
      (begin
        (map-set identity-recovery
          {identity-id: identity-id}
          {
            recovery-method: "multi-sig",
            backup-principals: backup-principals,
            recovery-threshold: threshold,
            recovery-window: u1440, ;; ~1 week
            last-recovery: none
          }
        )
        (match (map-get? digital-identities {identity-id: identity-id})
          identity-data
          (map-set digital-identities
            {identity-id: identity-id}
            (merge identity-data {recovery-enabled: true})
          )
          false
        )
        (ok true)
      )
      (err ERR-RECOVERY-FAILED)
    )
  )
)

;; Administrative Functions

(define-public (pause-system)
  (if (is-contract-owner tx-sender)
    (begin
      (var-set system-paused true)
      (ok true)
    )
    (err ERR-NOT-AUTHORIZED)
  )
)

(define-public (resume-system)
  (if (is-contract-owner tx-sender)
    (begin
      (var-set system-paused false)
      (ok true)
    )
    (err ERR-NOT-AUTHORIZED)
  )
)

;; Read-only Functions

(define-read-only (get-identity (identity-id uint))
  (map-get? digital-identities {identity-id: identity-id})
)

(define-read-only (get-identity-by-owner (owner principal))
  (match (map-get? principal-to-identity {owner: owner})
    mapping
    (map-get? digital-identities {identity-id: (get identity-id mapping)})
    none
  )
)

(define-read-only (get-credential (credential-id uint))
  (map-get? verifiable-credentials {credential-id: credential-id})
)

(define-read-only (get-attestation (attestation-id uint))
  (map-get? identity-attestations {attestation-id: attestation-id})
)

(define-read-only (get-privacy-settings (identity-id uint))
  (map-get? privacy-settings {identity-id: identity-id})
)

(define-read-only (has-access (identity-id uint) (accessor principal))
  (can-access-identity identity-id accessor)
)

(define-read-only (get-system-stats)
  {
    total-identities: (var-get total-identities),
    total-credentials: (var-get total-credentials),
    system-paused: (var-get system-paused)
  }
)

