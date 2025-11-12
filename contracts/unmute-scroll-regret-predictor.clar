;; title: unmute-scroll-regret-predictor
;; version: 1.0.0
;; summary: Forecasts disappointment after reading hundreds of accumulated messages
;; description: Smart contract that predicts regret probability based on chat patterns,
;;              message counts, and historical quality scores to help users decide
;;              whether unmuting a group chat is worth the effort.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-input (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-unauthorized (err u104))

;; Maximum values for validation
(define-constant max-message-count u10000)
(define-constant max-quality-score u100)
(define-constant max-regret-score u100)

;; Regret thresholds
(define-constant low-regret-threshold u30)
(define-constant medium-regret-threshold u60)
(define-constant high-regret-threshold u85)

;; Data Variables
(define-data-var total-predictions uint u0)
(define-data-var total-feedback-entries uint u0)
(define-data-var contract-paused bool false)

;; Data Maps

;; Store chat state snapshots for analysis
(define-map chat-states
  { user: principal, chat-id: uint }
  {
    message-count: uint,
    quality-score: uint,
    timestamp: uint,
    scroll-depth: uint,
    last-active: uint
  }
)

;; Store regret predictions
(define-map regret-predictions
  { user: principal, prediction-id: uint }
  {
    message-count: uint,
    predicted-regret: uint,
    confidence: uint,
    timestamp: uint,
    recommendation: (string-ascii 20)
  }
)

;; Store actual user feedback to improve predictions
(define-map regret-feedback
  { user: principal, feedback-id: uint }
  {
    prediction-id: uint,
    actual-regret: uint,
    scrolled-messages: uint,
    time-spent: uint,
    timestamp: uint
  }
)

;; Track user statistics
(define-map user-stats
  { user: principal }
  {
    total-predictions: uint,
    total-feedback: uint,
    average-regret: uint,
    accuracy-score: uint,
    last-prediction: uint
  }
)

;; Store chat history counters
(define-map user-chat-counter
  { user: principal }
  { counter: uint }
)

(define-map user-prediction-counter
  { user: principal }
  { counter: uint }
)

(define-map user-feedback-counter
  { user: principal }
  { counter: uint }
)

;; Private Functions

;; Calculate regret score based on message count and quality
(define-private (calculate-regret-score (message-count uint) (quality-score uint))
  (let
    (
      ;; More messages = higher potential regret
      (message-factor (/ (* message-count u100) max-message-count))
      ;; Lower quality = higher regret
      (quality-factor (- u100 quality-score))
      ;; Weighted combination
      (raw-score (/ (+ (* message-factor u60) (* quality-factor u40)) u100))
    )
    ;; Cap at max score
    (if (> raw-score max-regret-score)
      max-regret-score
      raw-score
    )
  )
)

;; Calculate confidence level based on data quality
(define-private (calculate-confidence (message-count uint) (has-history bool))
  (let
    (
      (base-confidence (if has-history u80 u50))
      (message-boost (if (> message-count u50) u10 u0))
    )
    (+ base-confidence message-boost)
  )
)

;; Generate recommendation string
(define-private (get-recommendation (regret-score uint))
  (if (<= regret-score low-regret-threshold)
    "unmute-safe"
    (if (<= regret-score medium-regret-threshold)
      "unmute-caution"
      "stay-muted"
    )
  )
)

;; Get or initialize counter
(define-private (get-user-chat-count (user principal))
  (default-to u0
    (get counter (map-get? user-chat-counter { user: user }))
  )
)

(define-private (get-user-prediction-count (user principal))
  (default-to u0
    (get counter (map-get? user-prediction-counter { user: user }))
  )
)

(define-private (get-user-feedback-count (user principal))
  (default-to u0
    (get counter (map-get? user-feedback-counter { user: user }))
  )
)

;; Increment counters
(define-private (increment-chat-counter (user principal))
  (let ((current (get-user-chat-count user)))
    (map-set user-chat-counter { user: user } { counter: (+ current u1) })
    (+ current u1)
  )
)

(define-private (increment-prediction-counter (user principal))
  (let ((current (get-user-prediction-count user)))
    (map-set user-prediction-counter { user: user } { counter: (+ current u1) })
    (+ current u1)
  )
)

(define-private (increment-feedback-counter (user principal))
  (let ((current (get-user-feedback-count user)))
    (map-set user-feedback-counter { user: user } { counter: (+ current u1) })
    (+ current u1)
  )
)

;; Public Functions

;; Record a chat state for future analysis
(define-public (record-chat-state (message-count uint) (quality-score uint) (scroll-depth uint))
  (begin
    (asserts! (not (var-get contract-paused)) err-unauthorized)
    (asserts! (<= message-count max-message-count) err-invalid-input)
    (asserts! (<= quality-score max-quality-score) err-invalid-input)
    
    (let
      (
        (user tx-sender)
        (chat-id (increment-chat-counter user))
      )
      (map-set chat-states
        { user: user, chat-id: chat-id }
        {
          message-count: message-count,
          quality-score: quality-score,
          timestamp: stacks-block-height,
          scroll-depth: scroll-depth,
          last-active: stacks-block-height
        }
      )
      (ok chat-id)
    )
  )
)

;; Generate regret prediction
(define-public (predict-regret (message-count uint))
  (begin
    (asserts! (not (var-get contract-paused)) err-unauthorized)
    (asserts! (<= message-count max-message-count) err-invalid-input)
    (asserts! (> message-count u0) err-invalid-input)
    
    (let
      (
        (user tx-sender)
        (prediction-id (increment-prediction-counter user))
        ;; Estimate quality based on message count (simplified heuristic)
        (estimated-quality (if (> message-count u200) u30 u70))
        (regret-score (calculate-regret-score message-count estimated-quality))
        (has-history (is-some (map-get? user-stats { user: user })))
        (confidence (calculate-confidence message-count has-history))
        (recommendation (get-recommendation regret-score))
      )
      ;; Store prediction
      (map-set regret-predictions
        { user: user, prediction-id: prediction-id }
        {
          message-count: message-count,
          predicted-regret: regret-score,
          confidence: confidence,
          timestamp: stacks-block-height,
          recommendation: recommendation
        }
      )
      
      ;; Update global counter
      (var-set total-predictions (+ (var-get total-predictions) u1))
      
      ;; Update user stats
      (match (map-get? user-stats { user: user })
        existing-stats
          (map-set user-stats { user: user }
            (merge existing-stats {
              total-predictions: (+ (get total-predictions existing-stats) u1),
              last-prediction: stacks-block-height
            })
          )
        ;; Create new stats entry
        (map-set user-stats { user: user }
          {
            total-predictions: u1,
            total-feedback: u0,
            average-regret: u0,
            accuracy-score: u0,
            last-prediction: stacks-block-height
          }
        )
      )
      
      (ok {
        prediction-id: prediction-id,
        regret-score: regret-score,
        confidence: confidence,
        recommendation: recommendation
      })
    )
  )
)

;; Submit feedback on actual regret experienced
(define-public (submit-feedback (prediction-id uint) (actual-regret uint) (scrolled-messages uint) (time-spent uint))
  (begin
    (asserts! (not (var-get contract-paused)) err-unauthorized)
    (asserts! (<= actual-regret max-regret-score) err-invalid-input)
    
    (let
      (
        (user tx-sender)
        (feedback-id (increment-feedback-counter user))
      )
      ;; Verify prediction exists
      (asserts! (is-some (map-get? regret-predictions { user: user, prediction-id: prediction-id })) err-not-found)
      
      ;; Store feedback
      (map-set regret-feedback
        { user: user, feedback-id: feedback-id }
        {
          prediction-id: prediction-id,
          actual-regret: actual-regret,
          scrolled-messages: scrolled-messages,
          time-spent: time-spent,
          timestamp: stacks-block-height
        }
      )
      
      ;; Update counters
      (var-set total-feedback-entries (+ (var-get total-feedback-entries) u1))
      
      (ok feedback-id)
    )
  )
)

;; Admin function to pause contract
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Admin function to resume contract
(define-public (resume-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Read-Only Functions

;; Get chat state
(define-read-only (get-chat-state (user principal) (chat-id uint))
  (ok (map-get? chat-states { user: user, chat-id: chat-id }))
)

;; Get prediction details
(define-read-only (get-prediction (user principal) (prediction-id uint))
  (ok (map-get? regret-predictions { user: user, prediction-id: prediction-id }))
)

;; Get feedback details
(define-read-only (get-feedback (user principal) (feedback-id uint))
  (ok (map-get? regret-feedback { user: user, feedback-id: feedback-id }))
)

;; Get user statistics
(define-read-only (get-user-statistics (user principal))
  (ok (map-get? user-stats { user: user }))
)

;; Get total predictions made
(define-read-only (get-total-predictions)
  (ok (var-get total-predictions))
)

;; Get total feedback entries
(define-read-only (get-total-feedback)
  (ok (var-get total-feedback-entries))
)

;; Check if contract is paused
(define-read-only (is-paused)
  (ok (var-get contract-paused))
)

;; Get contract owner
(define-read-only (get-owner)
  (ok contract-owner)
)

