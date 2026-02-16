;; title: SupervisorRank
;; version: 1.0.0
;; summary: Content supervision reputation contract measuring oversight effectiveness, bias metrics, and appeal rates
;; description: This contract tracks supervisor performance metrics including decisions, appeals,
;;              bias indicators, and community-validated scoring through oracle systems.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-score (err u104))
(define-constant err-invalid-oracle (err u105))
(define-constant err-insufficient-validations (err u106))

;; Minimum validations required for score confirmation
(define-constant min-oracle-validations u3)

;; Data Variables
(define-data-var next-supervisor-id uint u1)
(define-data-var next-decision-id uint u1)
(define-data-var next-appeal-id uint u1)

;; Data Maps

;; Supervisor registry and reputation data
(define-map supervisors
    { supervisor-id: uint }
    {
        address: principal,
        total-decisions: uint,
        upheld-decisions: uint,
        overturned-decisions: uint,
        total-appeals: uint,
        successful-appeals: uint,
        bias-score: uint,  ;; 0-100, lower is better
        effectiveness-score: uint,  ;; 0-100, higher is better
        active: bool,
        registered-at: uint
    }
)

;; Map supervisor address to their ID
(define-map supervisor-address-to-id
    { address: principal }
    { supervisor-id: uint }
)

;; Content moderation decisions
(define-map decisions
    { decision-id: uint }
    {
        supervisor-id: uint,
        content-id: (string-ascii 64),
        decision-type: (string-ascii 20),  ;; "approved", "rejected", "flagged"
        reason: (string-ascii 256),
        timestamp: uint,
        appealed: bool,
        upheld: bool
    }
)

;; Appeal records
(define-map appeals
    { appeal-id: uint }
    {
        decision-id: uint,
        appellant: principal,
        reason: (string-ascii 256),
        outcome: (string-ascii 20),  ;; "pending", "upheld", "overturned"
        reviewed-by: (optional uint),  ;; supervisor-id who reviewed
        timestamp: uint,
        resolved-at: (optional uint)
    }
)

;; Oracle validators for community scoring
(define-map oracles
    { oracle-address: principal }
    {
        active: bool,
        validations-count: uint,
        reputation: uint,  ;; 0-100
        registered-at: uint
    }
)

;; Pending score validations from oracles
(define-map score-validations
    { supervisor-id: uint, oracle-address: principal }
    {
        effectiveness-score: uint,
        bias-score: uint,
        timestamp: uint,
        weight: uint  ;; Based on oracle reputation
    }
)

;; Aggregate validation data per supervisor
(define-map validation-aggregates
    { supervisor-id: uint }
    {
        total-validations: uint,
        total-effectiveness: uint,
        total-bias: uint,
        total-weight: uint,
        last-update: uint
    }
)

;; Public Functions

;; Register a new supervisor
(define-public (register-supervisor)
    (let
        (
            (supervisor-id (var-get next-supervisor-id))
            (caller tx-sender)
        )
        (asserts! (is-none (map-get? supervisor-address-to-id { address: caller })) err-already-exists)

        (map-set supervisors
            { supervisor-id: supervisor-id }
            {
                address: caller,
                total-decisions: u0,
                upheld-decisions: u0,
                overturned-decisions: u0,
                total-appeals: u0,
                successful-appeals: u0,
                bias-score: u50,  ;; Start neutral
                effectiveness-score: u50,  ;; Start neutral
                active: true,
                registered-at: stacks-block-height
            }
        )

        (map-set supervisor-address-to-id
            { address: caller }
            { supervisor-id: supervisor-id }
        )

        (var-set next-supervisor-id (+ supervisor-id u1))
        (ok supervisor-id)
    )
)

;; Record a moderation decision
(define-public (record-decision (content-id (string-ascii 64)) (decision-type (string-ascii 20)) (reason (string-ascii 256)))
    (let
        (
            (caller tx-sender)
            (supervisor-lookup (map-get? supervisor-address-to-id { address: caller }))
            (decision-id (var-get next-decision-id))
        )
        (asserts! (is-some supervisor-lookup) err-unauthorized)

        (let
            (
                (supervisor-id (get supervisor-id (unwrap-panic supervisor-lookup)))
                (supervisor-data (unwrap! (map-get? supervisors { supervisor-id: supervisor-id }) err-not-found))
            )
            (asserts! (get active supervisor-data) err-unauthorized)

            ;; Record the decision
            (map-set decisions
                { decision-id: decision-id }
                {
                    supervisor-id: supervisor-id,
                    content-id: content-id,
                    decision-type: decision-type,
                    reason: reason,
                    timestamp: stacks-block-height,
                    appealed: false,
                    upheld: true
                }
            )

            ;; Update supervisor stats
            (map-set supervisors
                { supervisor-id: supervisor-id }
                (merge supervisor-data { total-decisions: (+ (get total-decisions supervisor-data) u1) })
            )

            (var-set next-decision-id (+ decision-id u1))
            (ok decision-id)
        )
    )
)

;; File an appeal against a decision
(define-public (file-appeal (decision-id uint) (reason (string-ascii 256)))
    (let
        (
            (caller tx-sender)
            (decision-data (unwrap! (map-get? decisions { decision-id: decision-id }) err-not-found))
            (appeal-id (var-get next-appeal-id))
        )
        (asserts! (not (get appealed decision-data)) err-already-exists)

        ;; Create appeal record
        (map-set appeals
            { appeal-id: appeal-id }
            {
                decision-id: decision-id,
                appellant: caller,
                reason: reason,
                outcome: "pending",
                reviewed-by: none,
                timestamp: stacks-block-height,
                resolved-at: none
            }
        )

        ;; Mark decision as appealed
        (map-set decisions
            { decision-id: decision-id }
            (merge decision-data { appealed: true })
        )

        ;; Update supervisor appeal count
        (let
            (
                (supervisor-id (get supervisor-id decision-data))
                (supervisor-data (unwrap! (map-get? supervisors { supervisor-id: supervisor-id }) err-not-found))
            )
            (map-set supervisors
                { supervisor-id: supervisor-id }
                (merge supervisor-data { total-appeals: (+ (get total-appeals supervisor-data) u1) })
            )
        )

        (var-set next-appeal-id (+ appeal-id u1))
        (ok appeal-id)
    )
)

;; Resolve an appeal (only contract owner or authorized reviewers)
(define-public (resolve-appeal (appeal-id uint) (outcome (string-ascii 20)) (reviewer-id uint))
    (let
        (
            (caller tx-sender)
            (appeal-data (unwrap! (map-get? appeals { appeal-id: appeal-id }) err-not-found))
            (reviewer-data (unwrap! (map-get? supervisors { supervisor-id: reviewer-id }) err-not-found))
        )
        (asserts! (or (is-eq caller contract-owner) (is-eq caller (get address reviewer-data))) err-unauthorized)
        (asserts! (is-eq (get outcome appeal-data) "pending") err-already-exists)

        (let
            (
                (decision-id (get decision-id appeal-data))
                (decision-data (unwrap! (map-get? decisions { decision-id: decision-id }) err-not-found))
                (original-supervisor-id (get supervisor-id decision-data))
                (supervisor-data (unwrap! (map-get? supervisors { supervisor-id: original-supervisor-id }) err-not-found))
                (is-overturned (is-eq outcome "overturned"))
            )
            ;; Update appeal record
            (map-set appeals
                { appeal-id: appeal-id }
                (merge appeal-data {
                    outcome: outcome,
                    reviewed-by: (some reviewer-id),
                    resolved-at: (some stacks-block-height)
                })
            )

            ;; Update decision record
            (map-set decisions
                { decision-id: decision-id }
                (merge decision-data { upheld: (not is-overturned) })
            )

            ;; Update supervisor statistics
            (map-set supervisors
                { supervisor-id: original-supervisor-id }
                (merge supervisor-data {
                    upheld-decisions: (if is-overturned
                        (get upheld-decisions supervisor-data)
                        (+ (get upheld-decisions supervisor-data) u1)),
                    overturned-decisions: (if is-overturned
                        (+ (get overturned-decisions supervisor-data) u1)
                        (get overturned-decisions supervisor-data)),
                    successful-appeals: (if is-overturned
                        (+ (get successful-appeals supervisor-data) u1)
                        (get successful-appeals supervisor-data))
                })
            )

            (ok true)
        )
    )
)

;; Register as an oracle validator
(define-public (register-oracle)
    (let
        (
            (caller tx-sender)
        )
        (asserts! (is-none (map-get? oracles { oracle-address: caller })) err-already-exists)

        (map-set oracles
            { oracle-address: caller }
            {
                active: true,
                validations-count: u0,
                reputation: u50,  ;; Start neutral
                registered-at: stacks-block-height
            }
        )

        (ok true)
    )
)

;; Submit oracle validation for supervisor scores
(define-public (submit-oracle-validation (supervisor-id uint) (effectiveness-score uint) (bias-score uint))
    (let
        (
            (caller tx-sender)
            (oracle-data (unwrap! (map-get? oracles { oracle-address: caller }) err-invalid-oracle))
        )
        (asserts! (get active oracle-data) err-unauthorized)
        (asserts! (is-some (map-get? supervisors { supervisor-id: supervisor-id })) err-not-found)
        (asserts! (and (<= effectiveness-score u100) (<= bias-score u100)) err-invalid-score)

        (let
            (
                (weight (/ (get reputation oracle-data) u10))  ;; Weight based on oracle reputation
                (existing-aggregate (default-to
                    { total-validations: u0, total-effectiveness: u0, total-bias: u0, total-weight: u0, last-update: u0 }
                    (map-get? validation-aggregates { supervisor-id: supervisor-id })
                ))
            )
            ;; Store individual validation
            (map-set score-validations
                { supervisor-id: supervisor-id, oracle-address: caller }
                {
                    effectiveness-score: effectiveness-score,
                    bias-score: bias-score,
                    timestamp: stacks-block-height,
                    weight: weight
                }
            )

            ;; Update aggregate
            (map-set validation-aggregates
                { supervisor-id: supervisor-id }
                {
                    total-validations: (+ (get total-validations existing-aggregate) u1),
                    total-effectiveness: (+ (get total-effectiveness existing-aggregate) (* effectiveness-score weight)),
                    total-bias: (+ (get total-bias existing-aggregate) (* bias-score weight)),
                    total-weight: (+ (get total-weight existing-aggregate) weight),
                    last-update: stacks-block-height
                }
            )

            ;; Update oracle stats
            (map-set oracles
                { oracle-address: caller }
                (merge oracle-data { validations-count: (+ (get validations-count oracle-data) u1) })
            )

            (ok true)
        )
    )
)

;; Finalize supervisor scores based on oracle validations
(define-public (finalize-supervisor-scores (supervisor-id uint))
    (let
        (
            (supervisor-data (unwrap! (map-get? supervisors { supervisor-id: supervisor-id }) err-not-found))
            (aggregate (unwrap! (map-get? validation-aggregates { supervisor-id: supervisor-id }) err-not-found))
        )
        (asserts! (>= (get total-validations aggregate) min-oracle-validations) err-insufficient-validations)

        (let
            (
                (final-effectiveness (/ (get total-effectiveness aggregate) (get total-weight aggregate)))
                (final-bias (/ (get total-bias aggregate) (get total-weight aggregate)))
            )
            ;; Update supervisor with finalized scores
            (map-set supervisors
                { supervisor-id: supervisor-id }
                (merge supervisor-data {
                    effectiveness-score: final-effectiveness,
                    bias-score: final-bias
                })
            )

            (ok { effectiveness: final-effectiveness, bias: final-bias })
        )
    )
)

;; Deactivate a supervisor (owner only)
(define-public (deactivate-supervisor (supervisor-id uint))
    (let
        (
            (supervisor-data (unwrap! (map-get? supervisors { supervisor-id: supervisor-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        (map-set supervisors
            { supervisor-id: supervisor-id }
            (merge supervisor-data { active: false })
        )

        (ok true)
    )
)

;; Read-Only Functions

;; Get supervisor data by ID
(define-read-only (get-supervisor (supervisor-id uint))
    (ok (map-get? supervisors { supervisor-id: supervisor-id }))
)

;; Get supervisor ID by address
(define-read-only (get-supervisor-id-by-address (address principal))
    (ok (map-get? supervisor-address-to-id { address: address }))
)

;; Get decision data
(define-read-only (get-decision (decision-id uint))
    (ok (map-get? decisions { decision-id: decision-id }))
)

;; Get appeal data
(define-read-only (get-appeal (appeal-id uint))
    (ok (map-get? appeals { appeal-id: appeal-id }))
)

;; Get oracle data
(define-read-only (get-oracle (oracle-address principal))
    (ok (map-get? oracles { oracle-address: oracle-address }))
)

;; Get validation aggregate for a supervisor
(define-read-only (get-validation-aggregate (supervisor-id uint))
    (ok (map-get? validation-aggregates { supervisor-id: supervisor-id }))
)

;; Calculate appeal rate for a supervisor
(define-read-only (get-appeal-rate (supervisor-id uint))
    (match (map-get? supervisors { supervisor-id: supervisor-id })
        supervisor-data
            (let
                (
                    (total-decisions (get total-decisions supervisor-data))
                    (total-appeals (get total-appeals supervisor-data))
                )
                (ok (if (> total-decisions u0)
                    (/ (* total-appeals u100) total-decisions)
                    u0
                ))
            )
        err-not-found
    )
)

;; Calculate overturn rate for a supervisor
(define-read-only (get-overturn-rate (supervisor-id uint))
    (match (map-get? supervisors { supervisor-id: supervisor-id })
        supervisor-data
            (let
                (
                    (total-appeals (get total-appeals supervisor-data))
                    (successful-appeals (get successful-appeals supervisor-data))
                )
                (ok (if (> total-appeals u0)
                    (/ (* successful-appeals u100) total-appeals)
                    u0
                ))
            )
        err-not-found
    )
)

;; Get comprehensive supervisor metrics
(define-read-only (get-supervisor-metrics (supervisor-id uint))
    (match (map-get? supervisors { supervisor-id: supervisor-id })
        supervisor-data
            (let
                (
                    (total-decisions (get total-decisions supervisor-data))
                    (total-appeals (get total-appeals supervisor-data))
                    (successful-appeals (get successful-appeals supervisor-data))
                    (appeal-rate (if (> total-decisions u0)
                        (/ (* total-appeals u100) total-decisions)
                        u0))
                    (overturn-rate (if (> total-appeals u0)
                        (/ (* successful-appeals u100) total-appeals)
                        u0))
                )
                (ok {
                    supervisor-id: supervisor-id,
                    total-decisions: total-decisions,
                    upheld-decisions: (get upheld-decisions supervisor-data),
                    overturned-decisions: (get overturned-decisions supervisor-data),
                    appeal-rate: appeal-rate,
                    overturn-rate: overturn-rate,
                    bias-score: (get bias-score supervisor-data),
                    effectiveness-score: (get effectiveness-score supervisor-data),
                    active: (get active supervisor-data)
                })
            )
        err-not-found
    )
)
