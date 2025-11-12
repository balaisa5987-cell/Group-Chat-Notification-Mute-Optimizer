;; title: group-relevance-decay-function
;; version: 1.0.0
;; summary: Models when active chat becomes notification spam
;; description: Smart contract that calculates and tracks group chat relevance decay
;;              over time, helping users identify when previously active conversations
;;              have degraded into notification spam territory.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-input (err u201))
(define-constant err-not-found (err u202))
(define-constant err-already-exists (err u203))
(define-constant err-unauthorized (err u204))

;; Decay model constants
(define-constant max-relevance-score u100)
(define-constant min-relevance-score u0)
(define-constant decay-rate-fast u15)     ;; 15% per time unit
(define-constant decay-rate-medium u10)   ;; 10% per time unit
(define-constant decay-rate-slow u5)      ;; 5% per time unit

;; Activity thresholds
(define-constant high-activity-threshold u80)
(define-constant medium-activity-threshold u50)
(define-constant low-activity-threshold u20)
(define-constant spam-threshold u15)

;; Time constants (in blocks)
(define-constant blocks-per-day u144)
(define-constant max-tracking-days u365)

;; Data Variables
(define-data-var total-groups-tracked uint u0)
(define-data-var total-decay-calculations uint u0)
(define-data-var contract-paused bool false)

;; Data Maps

;; Track group metadata and current state
(define-map group-info
  { group-id: (string-ascii 50) }
  {
    owner: principal,
    created-at: uint,
    current-relevance: uint,
    last-activity: uint,
    total-members: uint,
    activity-score: uint,
    decay-rate: uint,
    is-active: bool
  }
)

;; Store decay snapshots over time
(define-map decay-history
  { group-id: (string-ascii 50), snapshot-id: uint }
  {
    relevance-score: uint,
    timestamp: uint,
    days-since-activity: uint,
    decay-amount: uint,
    activity-level: (string-ascii 20)
  }
)

;; Track activity updates
(define-map activity-logs
  { group-id: (string-ascii 50), log-id: uint }
  {
    activity-score: uint,
    timestamp: uint,
    triggered-by: principal,
    relevance-before: uint,
    relevance-after: uint
  }
)

;; User subscriptions to groups
(define-map user-subscriptions
  { user: principal, group-id: (string-ascii 50) }
  {
    subscribed-at: uint,
    last-checked: uint,
    notification-threshold: uint,
    auto-mute-enabled: bool
  }
)

;; Counters for IDs
(define-map group-snapshot-counter
  { group-id: (string-ascii 50) }
  { counter: uint }
)

(define-map group-log-counter
  { group-id: (string-ascii 50) }
  { counter: uint }
)

;; Group ownership registry
(define-map group-exists
  { group-id: (string-ascii 50) }
  { exists: bool }
)

;; Private Functions

;; Calculate decay based on time elapsed and activity level
(define-private (calculate-decay-amount (current-relevance uint) (days-elapsed uint) (activity-score uint))
  (let
    (
      ;; Determine decay rate based on activity
      (rate (if (>= activity-score high-activity-threshold)
                decay-rate-slow
                (if (>= activity-score medium-activity-threshold)
                    decay-rate-medium
                    decay-rate-fast
                )
            ))
      ;; Calculate decay: relevance * rate * days / 100
      (decay-per-day (/ (* current-relevance rate) u100))
      (total-decay (* decay-per-day days-elapsed))
    )
    ;; Return decay amount, capped at current relevance
    (if (> total-decay current-relevance)
        current-relevance
        total-decay
    )
  )
)

;; Apply decay to relevance score
(define-private (apply-decay (current-relevance uint) (decay-amount uint))
  (if (> decay-amount current-relevance)
      min-relevance-score
      (- current-relevance decay-amount)
  )
)

;; Boost relevance based on new activity
(define-private (calculate-activity-boost (current-relevance uint) (activity-score uint))
  (let
    (
      ;; Higher activity = more boost
      (boost-amount (/ (* activity-score u30) u100))
      (new-relevance (+ current-relevance boost-amount))
    )
    ;; Cap at maximum
    (if (> new-relevance max-relevance-score)
        max-relevance-score
        new-relevance
    )
  )
)

;; Determine activity level string
(define-private (get-activity-level (relevance uint))
  (if (>= relevance high-activity-threshold)
      "high"
      (if (>= relevance medium-activity-threshold)
          "medium"
          (if (>= relevance low-activity-threshold)
              "low"
              "spam"
          )
      )
  )
)

;; Convert blocks to days
(define-private (blocks-to-days (blocks uint))
  (/ blocks blocks-per-day)
)

;; Get or initialize counters
(define-private (get-snapshot-count (group-id (string-ascii 50)))
  (default-to u0
    (get counter (map-get? group-snapshot-counter { group-id: group-id }))
  )
)

(define-private (get-log-count (group-id (string-ascii 50)))
  (default-to u0
    (get counter (map-get? group-log-counter { group-id: group-id }))
  )
)

;; Increment counters
(define-private (increment-snapshot-counter (group-id (string-ascii 50)))
  (let ((current (get-snapshot-count group-id)))
    (map-set group-snapshot-counter { group-id: group-id } { counter: (+ current u1) })
    (+ current u1)
  )
)

(define-private (increment-log-counter (group-id (string-ascii 50)))
  (let ((current (get-log-count group-id)))
    (map-set group-log-counter { group-id: group-id } { counter: (+ current u1) })
    (+ current u1)
  )
)

;; Public Functions

;; Initialize tracking for a new group
(define-public (init-group-tracking (group-id (string-ascii 50)) (initial-activity uint) (member-count uint))
  (begin
    (asserts! (not (var-get contract-paused)) err-unauthorized)
    (asserts! (<= initial-activity max-relevance-score) err-invalid-input)
    (asserts! (> member-count u0) err-invalid-input)
    
    ;; Check if group already exists
    (asserts! (is-none (map-get? group-exists { group-id: group-id })) err-already-exists)
    
    ;; Create group entry
    (map-set group-info { group-id: group-id }
      {
        owner: tx-sender,
        created-at: stacks-block-height,
        current-relevance: initial-activity,
        last-activity: stacks-block-height,
        total-members: member-count,
        activity-score: initial-activity,
        decay-rate: decay-rate-medium,
        is-active: true
      }
    )
    
    ;; Mark as existing
    (map-set group-exists { group-id: group-id } { exists: true })
    
    ;; Update counter
    (var-set total-groups-tracked (+ (var-get total-groups-tracked) u1))
    
    (ok true)
  )
)

;; Calculate and apply decay for a group
(define-public (calculate-decay (group-id (string-ascii 50)) (days-elapsed uint))
  (begin
    (asserts! (not (var-get contract-paused)) err-unauthorized)
    (asserts! (<= days-elapsed max-tracking-days) err-invalid-input)
    
    (let
      (
        (group-data (unwrap! (map-get? group-info { group-id: group-id }) err-not-found))
        (current-rel (get current-relevance group-data))
        (activity (get activity-score group-data))
        (decay-amount (calculate-decay-amount current-rel days-elapsed activity))
        (new-relevance (apply-decay current-rel decay-amount))
        (snapshot-id (increment-snapshot-counter group-id))
      )
      ;; Update group info
      (map-set group-info { group-id: group-id }
        (merge group-data {
          current-relevance: new-relevance,
          is-active: (>= new-relevance spam-threshold)
        })
      )
      
      ;; Store snapshot
      (map-set decay-history
        { group-id: group-id, snapshot-id: snapshot-id }
        {
          relevance-score: new-relevance,
          timestamp: stacks-block-height,
          days-since-activity: days-elapsed,
          decay-amount: decay-amount,
          activity-level: (get-activity-level new-relevance)
        }
      )
      
      ;; Update counter
      (var-set total-decay-calculations (+ (var-get total-decay-calculations) u1))
      
      (ok {
        old-relevance: current-rel,
        new-relevance: new-relevance,
        decay-amount: decay-amount,
        should-mute: (< new-relevance spam-threshold)
      })
    )
  )
)

;; Update activity for a group (e.g., new messages)
(define-public (update-activity (group-id (string-ascii 50)) (new-activity-score uint))
  (begin
    (asserts! (not (var-get contract-paused)) err-unauthorized)
    (asserts! (<= new-activity-score max-relevance-score) err-invalid-input)
    
    (let
      (
        (group-data (unwrap! (map-get? group-info { group-id: group-id }) err-not-found))
        (old-relevance (get current-relevance group-data))
        (new-relevance (calculate-activity-boost old-relevance new-activity-score))
        (log-id (increment-log-counter group-id))
      )
      ;; Update group
      (map-set group-info { group-id: group-id }
        (merge group-data {
          current-relevance: new-relevance,
          last-activity: stacks-block-height,
          activity-score: new-activity-score,
          is-active: true
        })
      )
      
      ;; Log activity
      (map-set activity-logs
        { group-id: group-id, log-id: log-id }
        {
          activity-score: new-activity-score,
          timestamp: stacks-block-height,
          triggered-by: tx-sender,
          relevance-before: old-relevance,
          relevance-after: new-relevance
        }
      )
      
      (ok new-relevance)
    )
  )
)

;; Subscribe to group with notification preferences
(define-public (subscribe-to-group (group-id (string-ascii 50)) (notification-threshold uint) (auto-mute bool))
  (begin
    (asserts! (not (var-get contract-paused)) err-unauthorized)
    (asserts! (is-some (map-get? group-exists { group-id: group-id })) err-not-found)
    (asserts! (<= notification-threshold max-relevance-score) err-invalid-input)
    
    (map-set user-subscriptions
      { user: tx-sender, group-id: group-id }
      {
        subscribed-at: stacks-block-height,
        last-checked: stacks-block-height,
        notification-threshold: notification-threshold,
        auto-mute-enabled: auto-mute
      }
    )
    
    (ok true)
  )
)

;; Pause contract (admin only)
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Resume contract (admin only)
(define-public (resume-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Read-Only Functions

;; Get group information
(define-read-only (get-group-info (group-id (string-ascii 50)))
  (ok (map-get? group-info { group-id: group-id }))
)

;; Get decay snapshot
(define-read-only (get-decay-snapshot (group-id (string-ascii 50)) (snapshot-id uint))
  (ok (map-get? decay-history { group-id: group-id, snapshot-id: snapshot-id }))
)

;; Get activity log
(define-read-only (get-activity-log (group-id (string-ascii 50)) (log-id uint))
  (ok (map-get? activity-logs { group-id: group-id, log-id: log-id }))
)

;; Get user subscription
(define-read-only (get-subscription (user principal) (group-id (string-ascii 50)))
  (ok (map-get? user-subscriptions { user: user, group-id: group-id }))
)

;; Check if should mute based on threshold
(define-read-only (should-mute-group (group-id (string-ascii 50)))
  (match (map-get? group-info { group-id: group-id })
    group-data (ok (< (get current-relevance group-data) spam-threshold))
    err-not-found
  )
)

;; Get total groups tracked
(define-read-only (get-total-groups)
  (ok (var-get total-groups-tracked))
)

;; Get total decay calculations
(define-read-only (get-total-calculations)
  (ok (var-get total-decay-calculations))
)

;; Check if contract is paused
(define-read-only (is-paused)
  (ok (var-get contract-paused))
)

;; Get contract owner
(define-read-only (get-owner)
  (ok contract-owner)
)

;; Check group exists
(define-read-only (group-exists? (group-id (string-ascii 50)))
  (ok (is-some (map-get? group-exists { group-id: group-id })))
)

