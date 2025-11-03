;; title: inventory-signal
;; version: 1.0.0
;; summary: Publish medication inventory shortage/surplus signals with urgency and anonymized site id.
;; description: Self-contained contract for posting, updating, resolving, and querying inventory signals.

;; No traits or cross-contract calls are used.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-NOT-ACTIVE (err u102))
(define-constant ERR-BAD-INPUT (err u103))
(define-constant ERR-LIMIT-REACHED (err u104))

(define-constant KIND-SHORTAGE u0)
(define-constant KIND-SURPLUS u1)

(define-constant URGENCY-LOW u0)
(define-constant URGENCY-MEDIUM u1)
(define-constant URGENCY-HIGH u2)
(define-constant URGENCY-CRITICAL u3)

(define-constant MAX-DRUG-CODE u64)     ;; max bytes for drug code buffer
(define-constant MAX-SITE-ID u64)       ;; max bytes for anonymized site id
(define-constant MAX-ACTIVE-PER-OWNER u5)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables and maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var signal-id-counter uint u0)
(define-data-var total-count uint u0)
(define-data-var active-count uint u0)

;; active signals per owner (anti-spam guardrail)
(define-map active-by-owner { who: principal } { count: uint })

(define-map signals
  { id: uint }
  {
    owner: principal,
    drug: (buff 64),
    stock: uint,
    kind: uint,          ;; 0 shortage, 1 surplus
    urgency: uint,       ;; 0..3
    site: (buff 64),
    active: bool,
    posted-at: uint,
    updated-at: uint
  }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (next-id)
  (ok (+ u1 (var-get signal-id-counter))))

(define-private (buff-valid? (b (buff 64)) (max uint))
  (ok (<= (len b) max)))

(define-private (valid-kind? (k uint))
  (ok (or (is-eq k KIND-SHORTAGE) (is-eq k KIND-SURPLUS))))

(define-private (valid-urgency? (u uint))
  (ok (<= u URGENCY-CRITICAL)))

(define-private (inc-owner-active (p principal))
  (let
    (
      (current (default-to u0 (get count (map-get? active-by-owner { who: p }))))
    )
    (if (>= current MAX-ACTIVE-PER-OWNER)
      ERR-LIMIT-REACHED
      (begin
        (map-set active-by-owner { who: p } { count: (+ current u1) })
        (ok (+ current u1))
      )
    )
  )
)

(define-private (dec-owner-active (p principal))
  (let ((current (default-to u0 (get count (map-get? active-by-owner { who: p })))) )
    (if (is-eq current u0)
      (ok u0)
      (begin
        (map-set active-by-owner { who: p } { count: (- current u1) })
        (ok (- current u1))
      )
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public entrypoints
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (post-signal (drug (buff 64)) (stock uint) (kind uint) (urgency uint) (site (buff 64)))
  (begin
    (asserts! (> stock u0) ERR-BAD-INPUT)
    (asserts! (unwrap-panic (buff-valid? drug MAX-DRUG-CODE)) ERR-BAD-INPUT)
    (asserts! (unwrap-panic (buff-valid? site MAX-SITE-ID)) ERR-BAD-INPUT)
    (asserts! (unwrap-panic (valid-kind? kind)) ERR-BAD-INPUT)
    (asserts! (unwrap-panic (valid-urgency? urgency)) ERR-BAD-INPUT)
    (match (inc-owner-active tx-sender)
      cnt
      (begin
        (var-set signal-id-counter (+ (var-get signal-id-counter) u1))
        (var-set total-count (+ (var-get total-count) u1))
        (var-set active-count (+ (var-get active-count) u1))
        (let ((id (var-get signal-id-counter)))
          (map-set signals { id: id }
            {
              owner: tx-sender,
              drug: drug,
              stock: stock,
              kind: kind,
              urgency: urgency,
              site: site,
              active: true,
              posted-at: id,
              updated-at: id
            }
          )
          (ok id)
        )
      )
      err
      ERR-LIMIT-REACHED
    )
  )
)

(define-public (update-signal (id uint) (stock uint) (urgency uint) (site (buff 64)))
  (let ((rec (map-get? signals { id: id })))
    (match rec
      some
      (let (
            (owner (get owner some))
            (active (get active some))
          )
        (begin
          (asserts! (is-eq owner tx-sender) ERR-NOT-AUTHORIZED)
          (asserts! active ERR-NOT-ACTIVE)
          (asserts! (> stock u0) ERR-BAD-INPUT)
          (asserts! (unwrap-panic (buff-valid? site MAX-SITE-ID)) ERR-BAD-INPUT)
          (asserts! (unwrap-panic (valid-urgency? urgency)) ERR-BAD-INPUT)
          (map-set signals { id: id }
            (merge some { stock: stock, urgency: urgency, site: site, updated-at: id })
          )
          (ok true)
        )
      )
      ERR-NOT-FOUND
    )
  )
)

(define-public (resolve-signal (id uint))
  (let ((rec (map-get? signals { id: id })))
    (match rec
      some
      (let ((owner (get owner some)) (active (get active some)))
        (begin
          (asserts! (is-eq owner tx-sender) ERR-NOT-AUTHORIZED)
          (asserts! active ERR-NOT-ACTIVE)
          (map-set signals { id: id } (merge some { active: false, updated-at: id }))
          (var-set active-count (- (var-get active-count) u1))
          (unwrap-panic (dec-owner-active owner))
          (ok true)
        )
      )
      ERR-NOT-FOUND
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-signal (id uint))
  (ok (map-get? signals { id: id })))

(define-read-only (get-counters)
  (ok { total: (var-get total-count), active: (var-get active-count), next: (+ (var-get signal-id-counter) u1) }))

(define-read-only (get-owner-active (who principal))
  (ok (default-to u0 (get count (map-get? active-by-owner { who: who })))) )
