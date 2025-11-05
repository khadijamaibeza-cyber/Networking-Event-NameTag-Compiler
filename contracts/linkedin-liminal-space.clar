;; title: linkedin-liminal-space
;; version: 1.0.0
;; summary: Creates connections destined for polite silence
;; description: Manages professional networking connections with status tracking,
;;              timestamps, and mutual verification in the awkward liminal space
;;              between making a connection and actually maintaining it.

;; ============================================
;; Constants - Error Codes
;; ============================================
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-CONNECTION-EXISTS (err u101))
(define-constant ERR-CONNECTION-NOT-FOUND (err u102))
(define-constant ERR-INVALID-STATUS (err u103))
(define-constant ERR-SELF-CONNECTION (err u104))
(define-constant ERR-ALREADY-RESPONDED (err u105))
(define-constant ERR-INVALID-MESSAGE (err u106))

;; Connection Status Constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-ACCEPTED u1)
(define-constant STATUS-IGNORED u2)
(define-constant STATUS-AWKWARD u3)

;; ============================================
;; Data Variables
;; ============================================
(define-data-var connection-nonce uint u0)
(define-data-var total-connections uint u0)
(define-data-var total-ignored uint u0)
(define-data-var total-awkward uint u0)

;; ============================================
;; Data Maps
;; ============================================

;; Main connection storage: connection-id => connection details
(define-map connections
  { connection-id: uint }
  {
    initiator: principal,
    recipient: principal,
    status: uint,
    created-at: uint,
    responded-at: (optional uint),
    small-talk-topic: (string-ascii 100),
    awkwardness-level: uint,
    follow-up-likelihood: uint
  }
)

;; Track connections between two principals
(define-map connection-pairs
  { user-a: principal, user-b: principal }
  { connection-id: uint }
)

;; Track all connections initiated by a user
(define-map user-initiated-connections
  { user: principal, index: uint }
  { connection-id: uint }
)

;; Track count of initiated connections per user
(define-map user-initiated-count
  { user: principal }
  { count: uint }
)

;; Track all connections received by a user
(define-map user-received-connections
  { user: principal, index: uint }
  { connection-id: uint }
)

;; Track count of received connections per user
(define-map user-received-count
  { user: principal }
  { count: uint }
)

;; Track messages exchanged in connection
(define-map connection-messages
  { connection-id: uint, message-index: uint }
  {
    sender: principal,
    message: (string-ascii 256),
    timestamp: uint
  }
)

;; Track message count per connection
(define-map connection-message-count
  { connection-id: uint }
  { count: uint }
)

;; ============================================
;; Private Helper Functions
;; ============================================

;; Generate ordered pair key for connection-pairs map
(define-private (get-ordered-pair (user-a principal) (user-b principal))
  (if (< (len (unwrap-panic (to-consensus-buff? user-a)))
         (len (unwrap-panic (to-consensus-buff? user-b))))
    { user-a: user-a, user-b: user-b }
    { user-a: user-b, user-b: user-a }
  )
)

;; Get or initialize user initiated count
(define-private (get-user-initiated-count (user principal))
  (default-to u0 (get count (map-get? user-initiated-count { user: user })))
)

;; Get or initialize user received count
(define-private (get-user-received-count (user principal))
  (default-to u0 (get count (map-get? user-received-count { user: user })))
)

;; Get or initialize message count
(define-private (get-message-count (connection-id uint))
  (default-to u0 (get count (map-get? connection-message-count { connection-id: connection-id })))
)

;; Calculate awkwardness level based on response time (blocks)
(define-private (calculate-awkwardness (response-time uint))
  (if (<= response-time u10)
    u1  ;; Quick response = low awkwardness
    (if (<= response-time u100)
      u2  ;; Medium response
      (if (<= response-time u1000)
        u3  ;; Slow response
        u4  ;; Very slow = maximum awkwardness
      )
    )
  )
)

;; ============================================
;; Public Functions
;; ============================================

;; Create a new connection request
(define-public (create-connection 
  (recipient principal) 
  (small-talk-topic (string-ascii 100))
  (initial-follow-up-likelihood uint))
  (let
    (
      (connection-id (var-get connection-nonce))
      (initiator tx-sender)
      (current-block stacks-block-height)
      (initiated-count (get-user-initiated-count initiator))
      (received-count (get-user-received-count recipient))
      (pair-key (get-ordered-pair initiator recipient))
    )
    ;; Validations
    (asserts! (not (is-eq initiator recipient)) ERR-SELF-CONNECTION)
    (asserts! (is-none (map-get? connection-pairs pair-key)) ERR-CONNECTION-EXISTS)
    (asserts! (<= initial-follow-up-likelihood u100) ERR-INVALID-STATUS)
    
    ;; Store connection
    (map-set connections
      { connection-id: connection-id }
      {
        initiator: initiator,
        recipient: recipient,
        status: STATUS-PENDING,
        created-at: current-block,
        responded-at: none,
        small-talk-topic: small-talk-topic,
        awkwardness-level: u0,
        follow-up-likelihood: initial-follow-up-likelihood
      }
    )
    
    ;; Store pair mapping
    (map-set connection-pairs pair-key { connection-id: connection-id })
    
    ;; Track initiated connection
    (map-set user-initiated-connections
      { user: initiator, index: initiated-count }
      { connection-id: connection-id }
    )
    (map-set user-initiated-count
      { user: initiator }
      { count: (+ initiated-count u1) }
    )
    
    ;; Track received connection
    (map-set user-received-connections
      { user: recipient, index: received-count }
      { connection-id: connection-id }
    )
    (map-set user-received-count
      { user: recipient }
      { count: (+ received-count u1) }
    )
    
    ;; Update global counters
    (var-set connection-nonce (+ connection-id u1))
    (var-set total-connections (+ (var-get total-connections) u1))
    
    (ok connection-id)
  )
)

;; Respond to a connection request
(define-public (respond-to-connection (connection-id uint) (new-status uint))
  (let
    (
      (connection (unwrap! (map-get? connections { connection-id: connection-id }) ERR-CONNECTION-NOT-FOUND))
      (current-block stacks-block-height)
      (response-time (- current-block (get created-at connection)))
      (awkwardness (calculate-awkwardness response-time))
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get recipient connection)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status connection) STATUS-PENDING) ERR-ALREADY-RESPONDED)
    (asserts! (or (is-eq new-status STATUS-ACCEPTED) 
                  (is-eq new-status STATUS-IGNORED)
                  (is-eq new-status STATUS-AWKWARD)) ERR-INVALID-STATUS)
    
    ;; Update connection
    (map-set connections
      { connection-id: connection-id }
      (merge connection {
        status: new-status,
        responded-at: (some current-block),
        awkwardness-level: awkwardness
      })
    )
    
    ;; Update stats
    (if (is-eq new-status STATUS-IGNORED)
      (var-set total-ignored (+ (var-get total-ignored) u1))
      (if (is-eq new-status STATUS-AWKWARD)
        (var-set total-awkward (+ (var-get total-awkward) u1))
        true
      )
    )
    
    (ok true)
  )
)

;; Send a message in a connection
(define-public (send-message (connection-id uint) (message (string-ascii 256)))
  (let
    (
      (connection (unwrap! (map-get? connections { connection-id: connection-id }) ERR-CONNECTION-NOT-FOUND))
      (message-count (get-message-count connection-id))
      (current-block stacks-block-height)
    )
    ;; Validations
    (asserts! (or (is-eq tx-sender (get initiator connection))
                  (is-eq tx-sender (get recipient connection))) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq (len message) u0)) ERR-INVALID-MESSAGE)
    
    ;; Store message
    (map-set connection-messages
      { connection-id: connection-id, message-index: message-count }
      {
        sender: tx-sender,
        message: message,
        timestamp: current-block
      }
    )
    
    ;; Update message count
    (map-set connection-message-count
      { connection-id: connection-id }
      { count: (+ message-count u1) }
    )
    
    (ok message-count)
  )
)

;; Update follow-up likelihood (both parties can update)
(define-public (update-follow-up-likelihood (connection-id uint) (new-likelihood uint))
  (let
    (
      (connection (unwrap! (map-get? connections { connection-id: connection-id }) ERR-CONNECTION-NOT-FOUND))
    )
    ;; Validations
    (asserts! (or (is-eq tx-sender (get initiator connection))
                  (is-eq tx-sender (get recipient connection))) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-likelihood u100) ERR-INVALID-STATUS)
    
    ;; Update likelihood
    (map-set connections
      { connection-id: connection-id }
      (merge connection { follow-up-likelihood: new-likelihood })
    )
    
    (ok true)
  )
)

;; ============================================
;; Read-Only Functions
;; ============================================

;; Get connection details
(define-read-only (get-connection (connection-id uint))
  (map-get? connections { connection-id: connection-id })
)

;; Get connection between two users
(define-read-only (get-connection-between (user-a principal) (user-b principal))
  (let
    (
      (pair-key (get-ordered-pair user-a user-b))
      (pair-data (map-get? connection-pairs pair-key))
    )
    (match pair-data
      pair-value (map-get? connections { connection-id: (get connection-id pair-value) })
      none
    )
  )
)

;; Get user's initiated connection by index
(define-read-only (get-user-initiated-connection (user principal) (index uint))
  (let
    (
      (connection-data (map-get? user-initiated-connections { user: user, index: index }))
    )
    (match connection-data
      data (map-get? connections { connection-id: (get connection-id data) })
      none
    )
  )
)

;; Get user's received connection by index
(define-read-only (get-user-received-connection (user principal) (index uint))
  (let
    (
      (connection-data (map-get? user-received-connections { user: user, index: index }))
    )
    (match connection-data
      data (map-get? connections { connection-id: (get connection-id data) })
      none
    )
  )
)

;; Get message from connection
(define-read-only (get-connection-message (connection-id uint) (message-index uint))
  (map-get? connection-messages { connection-id: connection-id, message-index: message-index })
)

;; Get total initiated connections count for user
(define-read-only (get-initiated-count (user principal))
  (ok (get-user-initiated-count user))
)

;; Get total received connections count for user
(define-read-only (get-received-count (user principal))
  (ok (get-user-received-count user))
)

;; Get message count for connection
(define-read-only (get-connection-message-count (connection-id uint))
  (ok (get-message-count connection-id))
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-connections: (var-get total-connections),
    total-ignored: (var-get total-ignored),
    total-awkward: (var-get total-awkward),
    next-connection-id: (var-get connection-nonce)
  })
)

;; Get connection status text
(define-read-only (get-status-name (status uint))
  (if (is-eq status STATUS-PENDING)
    (ok "pending")
    (if (is-eq status STATUS-ACCEPTED)
      (ok "accepted")
      (if (is-eq status STATUS-IGNORED)
        (ok "ignored")
        (if (is-eq status STATUS-AWKWARD)
          (ok "awkward")
          ERR-INVALID-STATUS
        )
      )
    )
  )
)
