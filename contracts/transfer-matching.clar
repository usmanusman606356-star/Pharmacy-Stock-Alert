;; title: transfer-matching
;; version: 1.0.0
;; summary: Match surplus to shortage by creating transfer tickets with acceptance and receipt.
;; description: Self-contained contract to open, accept, complete, void tickets.

;; No traits or cross-contract calls are used.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-BAD-INPUT (err u202))
(define-constant ERR-ALREADY-ACCEPTED (err u203))
(define-constant ERR-NOT-ACCEPTED (err u204))
(define-constant ERR-ALREADY-CLOSED (err u205))

(define-constant MAX-DRUG-CODE u64)
(define-constant MAX-RECEIPT u64)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data vars & maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var ticket-id-counter uint u0)
(define-data-var open-count uint u0)

(define-map tickets
  { id: uint }
  {
    creator: principal,
    surplus: principal,
    shortage: principal,
    drug: (buff 64),
    qty: uint,
    accepted: bool,
    completed: bool,
    voided: bool,
    created-at: uint,
    accepted-at: (optional uint),
    completed-at: (optional uint),
    receipt: (optional (buff 64))
  }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (buff-valid? (b (buff 64)) (max uint))
  (ok (<= (len b) max)))

(define-read-only (next-id)
  (ok (+ (var-get ticket-id-counter) u1)))

(define-private (ensure-open (t (tuple
  (creator principal)
  (surplus principal)
  (shortage principal)
  (drug (buff 64))
  (qty uint)
  (accepted bool)
  (completed bool)
  (voided bool)
  (created-at uint)
  (accepted-at (optional uint))
  (completed-at (optional uint))
  (receipt (optional (buff 64)))
)))
  (begin
    (asserts! (not (get completed t)) ERR-ALREADY-CLOSED)
    (asserts! (not (get voided t)) ERR-ALREADY-CLOSED)
    (ok true)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public entrypoints
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (open-ticket (drug (buff 64)) (qty uint) (surplus principal) (shortage principal))
  (begin
    (asserts! (> qty u0) ERR-BAD-INPUT)
    (asserts! (not (is-eq surplus shortage)) ERR-BAD-INPUT)
    (asserts! (unwrap-panic (buff-valid? drug MAX-DRUG-CODE)) ERR-BAD-INPUT)
    (var-set ticket-id-counter (+ (var-get ticket-id-counter) u1))
    (var-set open-count (+ (var-get open-count) u1))
    (let ((id (var-get ticket-id-counter)))
      (map-set tickets { id: id }
        {
          creator: tx-sender,
          surplus: surplus,
          shortage: shortage,
          drug: drug,
          qty: qty,
          accepted: false,
          completed: false,
          voided: false,
          created-at: id,
          accepted-at: none,
          completed-at: none,
          receipt: none
        }
      )
      (ok id)
    )
  )
)

(define-public (accept-ticket (id uint))
  (let ((rec (map-get? tickets { id: id })))
    (match rec
      some
      (begin
        (unwrap-panic (ensure-open some))
        (asserts! (not (get accepted some)) ERR-ALREADY-ACCEPTED)
        ;; Only the non-creator counterparty may accept
        (let ((creator (get creator some)) (surplus (get surplus some)) (shortage (get shortage some)))
          (begin
            (asserts!
              (or (and (is-eq creator surplus) (is-eq tx-sender shortage))
                  (and (is-eq creator shortage) (is-eq tx-sender surplus)))
              ERR-NOT-AUTHORIZED)
            (map-set tickets { id: id } (merge some { accepted: true, accepted-at: (some id) }))
            (ok true)
          )
        )
      )
      ERR-NOT-FOUND
    )
  )
)

(define-public (void-ticket (id uint))
  (let ((rec (map-get? tickets { id: id })))
    (match rec
      some
      (begin
        (unwrap-panic (ensure-open some))
        (asserts! (is-eq (get creator some) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (get accepted some)) ERR-ALREADY-ACCEPTED)
        (map-set tickets { id: id } (merge some { voided: true }))
        (var-set open-count (- (var-get open-count) u1))
        (ok true)
      )
      ERR-NOT-FOUND
    )
  )
)

(define-public (complete-ticket (id uint) (receipt (buff 64)))
  (let ((rec (map-get? tickets { id: id })))
    (match rec
      some
      (begin
        (unwrap-panic (ensure-open some))
        (asserts! (get accepted some) ERR-NOT-ACCEPTED)
        ;; receiver (shortage) posts the receipt
        (asserts! (is-eq (get shortage some) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (unwrap-panic (buff-valid? receipt MAX-RECEIPT)) ERR-BAD-INPUT)
        (map-set tickets { id: id }
          (merge some { completed: true, completed-at: (some id), receipt: (some receipt) })
        )
        (var-set open-count (- (var-get open-count) u1))
        (ok true)
      )
      ERR-NOT-FOUND
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-ticket (id uint))
  (ok (map-get? tickets { id: id })))

(define-read-only (get-counters)
  (ok { open: (var-get open-count), next: (+ (var-get ticket-id-counter) u1) }))
