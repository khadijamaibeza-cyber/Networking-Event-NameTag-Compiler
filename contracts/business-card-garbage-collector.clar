;; title: business-card-garbage-collector
;; version: 1.0.0
;; summary: Manages lifecycle of cards from pocket to recycling
;; description: A comprehensive business card lifecycle management system that tracks
;;              cards from initial receipt through digitization, storage, and eventual
;;              disposal or recycling, promoting sustainability in professional networking.

;; ============================================
;; Constants - Error Codes
;; ============================================
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-CARD-NOT-FOUND (err u201))
(define-constant ERR-CARD-EXISTS (err u202))
(define-constant ERR-INVALID-STATUS (err u203))
(define-constant ERR-INVALID-LIFECYCLE-TRANSITION (err u204))
(define-constant ERR-ALREADY-DIGITIZED (err u205))
(define-constant ERR-NOT-DIGITIZED (err u206))
(define-constant ERR-INVALID-RATING (err u207))
(define-constant ERR-CARD-ALREADY-DISPOSED (err u208))

;; Lifecycle Status Constants
(define-constant LIFECYCLE-RECEIVED u0)
(define-constant LIFECYCLE-IN-POCKET u1)
(define-constant LIFECYCLE-ON-DESK u2)
(define-constant LIFECYCLE-DIGITIZED u3)
(define-constant LIFECYCLE-ARCHIVED u4)
(define-constant LIFECYCLE-RECYCLED u5)
(define-constant LIFECYCLE-DISCARDED u6)

;; Card Quality Constants
(define-constant QUALITY-PRISTINE u5)
(define-constant QUALITY-GOOD u4)
(define-constant QUALITY-AVERAGE u3)
(define-constant QUALITY-WORN u2)
(define-constant QUALITY-DAMAGED u1)

;; ============================================
;; Data Variables
;; ============================================
(define-data-var card-nonce uint u0)
(define-data-var total-cards uint u0)
(define-data-var total-digitized uint u0)
(define-data-var total-recycled uint u0)
(define-data-var total-discarded uint u0)
(define-data-var sustainability-score uint u0)

;; ============================================
;; Data Maps
;; ============================================

;; Main card storage: card-id => card details
(define-map business-cards
  { card-id: uint }
  {
    owner: principal,
    card-holder-name: (string-ascii 100),
    company: (string-ascii 100),
    received-at: uint,
    lifecycle-status: uint,
    quality: uint,
    is-digitized: bool,
    digitized-at: (optional uint),
    digital-storage-url: (optional (string-ascii 256)),
    usefulness-rating: uint,
    last-updated: uint,
    disposal-date: (optional uint),
    recycling-center: (optional (string-ascii 100))
  }
)

;; Track cards by owner
(define-map owner-cards
  { owner: principal, index: uint }
  { card-id: uint }
)

;; Track card count per owner
(define-map owner-card-count
  { owner: principal }
  { count: uint }
)

;; Track lifecycle transitions
(define-map lifecycle-history
  { card-id: uint, transition-index: uint }
  {
    from-status: uint,
    to-status: uint,
    timestamp: uint,
    notes: (string-ascii 200)
  }
)

;; Track transition count per card
(define-map lifecycle-transition-count
  { card-id: uint }
  { count: uint }
)

;; Track cards by status for statistics
(define-map cards-by-status
  { status: uint }
  { count: uint }
)

;; Track environmental impact per user
(define-map user-sustainability-stats
  { user: principal }
  {
    cards-digitized: uint,
    cards-recycled: uint,
    cards-discarded: uint,
    sustainability-score: uint
  }
)

;; ============================================
;; Private Helper Functions
;; ============================================

;; Get owner card count
(define-private (get-owner-card-count (owner principal))
  (default-to u0 (get count (map-get? owner-card-count { owner: owner })))
)

;; Get lifecycle transition count
(define-private (get-lifecycle-transition-count (card-id uint))
  (default-to u0 (get count (map-get? lifecycle-transition-count { card-id: card-id })))
)

;; Get cards by status count
(define-private (get-status-count (status uint))
  (default-to u0 (get count (map-get? cards-by-status { status: status })))
)

;; Update status count
(define-private (update-status-count (old-status uint) (new-status uint))
  (begin
    ;; Decrease old status count
    (map-set cards-by-status
      { status: old-status }
      { count: (if (> (get-status-count old-status) u0)
                  (- (get-status-count old-status) u1)
                  u0) }
    )
    ;; Increase new status count
    (map-set cards-by-status
      { status: new-status }
      { count: (+ (get-status-count new-status) u1) }
    )
    true
  )
)

;; Calculate sustainability score based on actions
(define-private (calculate-sustainability-score (digitized uint) (recycled uint) (discarded uint))
  (let
    (
      (digitize-points (* digitized u10))
      (recycle-points (* recycled u15))
      (discard-penalty (* discarded u5))
    )
    (if (> (+ digitize-points recycle-points) discard-penalty)
      (- (+ digitize-points recycle-points) discard-penalty)
      u0
    )
  )
)

;; Validate lifecycle transition
(define-private (is-valid-transition (from-status uint) (to-status uint))
  (or
    ;; From RECEIVED
    (and (is-eq from-status LIFECYCLE-RECEIVED)
         (or (is-eq to-status LIFECYCLE-IN-POCKET)
             (is-eq to-status LIFECYCLE-ON-DESK)
             (is-eq to-status LIFECYCLE-DIGITIZED)))
    ;; From IN-POCKET
    (and (is-eq from-status LIFECYCLE-IN-POCKET)
         (or (is-eq to-status LIFECYCLE-ON-DESK)
             (is-eq to-status LIFECYCLE-DIGITIZED)
             (is-eq to-status LIFECYCLE-DISCARDED)))
    ;; From ON-DESK
    (and (is-eq from-status LIFECYCLE-ON-DESK)
         (or (is-eq to-status LIFECYCLE-DIGITIZED)
             (is-eq to-status LIFECYCLE-ARCHIVED)
             (is-eq to-status LIFECYCLE-DISCARDED)))
    ;; From DIGITIZED
    (and (is-eq from-status LIFECYCLE-DIGITIZED)
         (or (is-eq to-status LIFECYCLE-ARCHIVED)
             (is-eq to-status LIFECYCLE-RECYCLED)
             (is-eq to-status LIFECYCLE-DISCARDED)))
    ;; From ARCHIVED
    (and (is-eq from-status LIFECYCLE-ARCHIVED)
         (or (is-eq to-status LIFECYCLE-RECYCLED)
             (is-eq to-status LIFECYCLE-DISCARDED)))
  )
)

;; ============================================
;; Public Functions
;; ============================================

;; Register a new business card
(define-public (register-card
  (card-holder-name (string-ascii 100))
  (company (string-ascii 100))
  (quality uint))
  (let
    (
      (card-id (var-get card-nonce))
      (owner tx-sender)
      (current-block stacks-block-height)
      (owner-count (get-owner-card-count owner))
    )
    ;; Validations
    (asserts! (<= quality QUALITY-PRISTINE) ERR-INVALID-RATING)
    (asserts! (>= quality QUALITY-DAMAGED) ERR-INVALID-RATING)
    
    ;; Store card
    (map-set business-cards
      { card-id: card-id }
      {
        owner: owner,
        card-holder-name: card-holder-name,
        company: company,
        received-at: current-block,
        lifecycle-status: LIFECYCLE-RECEIVED,
        quality: quality,
        is-digitized: false,
        digitized-at: none,
        digital-storage-url: none,
        usefulness-rating: u0,
        last-updated: current-block,
        disposal-date: none,
        recycling-center: none
      }
    )
    
    ;; Track owner's card
    (map-set owner-cards
      { owner: owner, index: owner-count }
      { card-id: card-id }
    )
    (map-set owner-card-count
      { owner: owner }
      { count: (+ owner-count u1) }
    )
    
    ;; Update status count
    (map-set cards-by-status
      { status: LIFECYCLE-RECEIVED }
      { count: (+ (get-status-count LIFECYCLE-RECEIVED) u1) }
    )
    
    ;; Update global counters
    (var-set card-nonce (+ card-id u1))
    (var-set total-cards (+ (var-get total-cards) u1))
    
    (ok card-id)
  )
)

;; Update lifecycle status of a card
(define-public (update-lifecycle-status
  (card-id uint)
  (new-status uint)
  (notes (string-ascii 200)))
  (let
    (
      (card (unwrap! (map-get? business-cards { card-id: card-id }) ERR-CARD-NOT-FOUND))
      (current-block stacks-block-height)
      (transition-count (get-lifecycle-transition-count card-id))
      (old-status (get lifecycle-status card))
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get owner card)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-transition old-status new-status) ERR-INVALID-LIFECYCLE-TRANSITION)
    (asserts! (<= new-status LIFECYCLE-DISCARDED) ERR-INVALID-STATUS)
    
    ;; Update card
    (map-set business-cards
      { card-id: card-id }
      (merge card {
        lifecycle-status: new-status,
        last-updated: current-block
      })
    )
    
    ;; Record transition
    (map-set lifecycle-history
      { card-id: card-id, transition-index: transition-count }
      {
        from-status: old-status,
        to-status: new-status,
        timestamp: current-block,
        notes: notes
      }
    )
    (map-set lifecycle-transition-count
      { card-id: card-id }
      { count: (+ transition-count u1) }
    )
    
    ;; Update status counts
    (update-status-count old-status new-status)
    
    (ok true)
  )
)

;; Digitize a business card
(define-public (digitize-card
  (card-id uint)
  (digital-storage-url (string-ascii 256)))
  (let
    (
      (card (unwrap! (map-get? business-cards { card-id: card-id }) ERR-CARD-NOT-FOUND))
      (current-block stacks-block-height)
      (user-stats (default-to
        { cards-digitized: u0, cards-recycled: u0, cards-discarded: u0, sustainability-score: u0 }
        (map-get? user-sustainability-stats { user: tx-sender })))
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get owner card)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-digitized card)) ERR-ALREADY-DIGITIZED)
    
    ;; Update card
    (map-set business-cards
      { card-id: card-id }
      (merge card {
        is-digitized: true,
        digitized-at: (some current-block),
        digital-storage-url: (some digital-storage-url),
        lifecycle-status: LIFECYCLE-DIGITIZED,
        last-updated: current-block
      })
    )
    
    ;; Update user sustainability stats
    (let
      (
        (new-digitized (+ (get cards-digitized user-stats) u1))
        (new-score (calculate-sustainability-score
                     new-digitized
                     (get cards-recycled user-stats)
                     (get cards-discarded user-stats)))
      )
      (map-set user-sustainability-stats
        { user: tx-sender }
        (merge user-stats {
          cards-digitized: new-digitized,
          sustainability-score: new-score
        })
      )
    )
    
    ;; Update global counter
    (var-set total-digitized (+ (var-get total-digitized) u1))
    (var-set sustainability-score (+ (var-get sustainability-score) u10))
    
    (ok true)
  )
)

;; Recycle a business card
(define-public (recycle-card
  (card-id uint)
  (recycling-center (string-ascii 100)))
  (let
    (
      (card (unwrap! (map-get? business-cards { card-id: card-id }) ERR-CARD-NOT-FOUND))
      (current-block stacks-block-height)
      (user-stats (default-to
        { cards-digitized: u0, cards-recycled: u0, cards-discarded: u0, sustainability-score: u0 }
        (map-get? user-sustainability-stats { user: tx-sender })))
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get owner card)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-digitized card) ERR-NOT-DIGITIZED)
    (asserts! (is-none (get disposal-date card)) ERR-CARD-ALREADY-DISPOSED)
    
    ;; Update card
    (map-set business-cards
      { card-id: card-id }
      (merge card {
        lifecycle-status: LIFECYCLE-RECYCLED,
        disposal-date: (some current-block),
        recycling-center: (some recycling-center),
        last-updated: current-block
      })
    )
    
    ;; Update user sustainability stats
    (let
      (
        (new-recycled (+ (get cards-recycled user-stats) u1))
        (new-score (calculate-sustainability-score
                     (get cards-digitized user-stats)
                     new-recycled
                     (get cards-discarded user-stats)))
      )
      (map-set user-sustainability-stats
        { user: tx-sender }
        (merge user-stats {
          cards-recycled: new-recycled,
          sustainability-score: new-score
        })
      )
    )
    
    ;; Update global counters
    (var-set total-recycled (+ (var-get total-recycled) u1))
    (var-set sustainability-score (+ (var-get sustainability-score) u15))
    
    (ok true)
  )
)

;; Rate card usefulness
(define-public (rate-card-usefulness (card-id uint) (rating uint))
  (let
    (
      (card (unwrap! (map-get? business-cards { card-id: card-id }) ERR-CARD-NOT-FOUND))
      (current-block stacks-block-height)
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get owner card)) ERR-NOT-AUTHORIZED)
    (asserts! (<= rating u10) ERR-INVALID-RATING)
    
    ;; Update card
    (map-set business-cards
      { card-id: card-id }
      (merge card {
        usefulness-rating: rating,
        last-updated: current-block
      })
    )
    
    (ok true)
  )
)

;; Discard a card (without recycling)
(define-public (discard-card (card-id uint))
  (let
    (
      (card (unwrap! (map-get? business-cards { card-id: card-id }) ERR-CARD-NOT-FOUND))
      (current-block stacks-block-height)
      (user-stats (default-to
        { cards-digitized: u0, cards-recycled: u0, cards-discarded: u0, sustainability-score: u0 }
        (map-get? user-sustainability-stats { user: tx-sender })))
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get owner card)) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (get disposal-date card)) ERR-CARD-ALREADY-DISPOSED)
    
    ;; Update card
    (map-set business-cards
      { card-id: card-id }
      (merge card {
        lifecycle-status: LIFECYCLE-DISCARDED,
        disposal-date: (some current-block),
        last-updated: current-block
      })
    )
    
    ;; Update user sustainability stats
    (let
      (
        (new-discarded (+ (get cards-discarded user-stats) u1))
        (new-score (calculate-sustainability-score
                     (get cards-digitized user-stats)
                     (get cards-recycled user-stats)
                     new-discarded))
      )
      (map-set user-sustainability-stats
        { user: tx-sender }
        (merge user-stats {
          cards-discarded: new-discarded,
          sustainability-score: new-score
        })
      )
    )
    
    ;; Update global counters
    (var-set total-discarded (+ (var-get total-discarded) u1))
    
    (ok true)
  )
)

;; ============================================
;; Read-Only Functions
;; ============================================

;; Get card details
(define-read-only (get-card (card-id uint))
  (map-get? business-cards { card-id: card-id })
)

;; Get owner's card by index
(define-read-only (get-owner-card (owner principal) (index uint))
  (let
    (
      (card-data (map-get? owner-cards { owner: owner, index: index }))
    )
    (match card-data
      data (map-get? business-cards { card-id: (get card-id data) })
      none
    )
  )
)

;; Get lifecycle transition
(define-read-only (get-lifecycle-transition (card-id uint) (transition-index uint))
  (map-get? lifecycle-history { card-id: card-id, transition-index: transition-index })
)

;; Get owner card count
(define-read-only (get-owner-card-count-public (owner principal))
  (ok (get-owner-card-count owner))
)

;; Get lifecycle transition count
(define-read-only (get-transition-count (card-id uint))
  (ok (get-lifecycle-transition-count card-id))
)

;; Get user sustainability stats
(define-read-only (get-user-sustainability (user principal))
  (ok (default-to
    { cards-digitized: u0, cards-recycled: u0, cards-discarded: u0, sustainability-score: u0 }
    (map-get? user-sustainability-stats { user: user })))
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-cards: (var-get total-cards),
    total-digitized: (var-get total-digitized),
    total-recycled: (var-get total-recycled),
    total-discarded: (var-get total-discarded),
    sustainability-score: (var-get sustainability-score),
    next-card-id: (var-get card-nonce)
  })
)

;; Get cards by status count
(define-read-only (get-cards-by-status-count (status uint))
  (ok (get-status-count status))
)

;; Get lifecycle status name
(define-read-only (get-lifecycle-status-name (status uint))
  (if (is-eq status LIFECYCLE-RECEIVED)
    (ok "received")
    (if (is-eq status LIFECYCLE-IN-POCKET)
      (ok "in-pocket")
      (if (is-eq status LIFECYCLE-ON-DESK)
        (ok "on-desk")
        (if (is-eq status LIFECYCLE-DIGITIZED)
          (ok "digitized")
          (if (is-eq status LIFECYCLE-ARCHIVED)
            (ok "archived")
            (if (is-eq status LIFECYCLE-RECYCLED)
              (ok "recycled")
              (if (is-eq status LIFECYCLE-DISCARDED)
                (ok "discarded")
                ERR-INVALID-STATUS
              )
            )
          )
        )
      )
    )
  )
)
