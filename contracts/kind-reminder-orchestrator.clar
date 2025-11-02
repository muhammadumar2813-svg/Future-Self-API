;; Kind Reminder Orchestrator
;; Schedules nudges your future self won't resent
;; Intelligent reminder system with adaptive frequency

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-invalid-params (err u204))
(define-constant err-reminder-inactive (err u205))
(define-constant err-too-soon (err u206))

;; Frequency constants (in blocks)
(define-constant min-frequency u10)
(define-constant max-frequency u1000)
(define-constant default-frequency u100)

;; Data Variables
(define-data-var reminder-nonce uint u0)
(define-data-var total-reminders-created uint u0)
(define-data-var total-reminders-sent uint u0)
(define-data-var total-responses-logged uint u0)

;; Data Maps
(define-map reminders
  { reminder-id: uint }
  {
    owner: principal,
    title: (string-ascii 100),
    message: (string-ascii 500),
    frequency: uint,
    last-sent: uint,
    next-scheduled: uint,
    priority: uint, ;; 1-5 scale
    active: bool,
    created-at: uint,
    total-sent: uint,
    response-count: uint,
    response-rate: uint
  }
)

(define-map user-reminders
  { user: principal, reminder-id: uint }
  { subscribed: bool }
)

(define-map reminder-responses
  { reminder-id: uint, response-id: uint }
  {
    timestamp: uint,
    response-type: (string-ascii 20),
    user-note: (optional (string-ascii 200))
  }
)

(define-map user-stats
  { user: principal }
  {
    total-reminders: uint,
    active-reminders: uint,
    total-responses: uint,
    preferred-frequency: uint
  }
)

(define-map reminder-settings
  { reminder-id: uint }
  {
    escalate-on-miss: bool,
    max-escalation-level: uint,
    current-escalation: uint,
    snooze-count: uint,
    auto-adjust-frequency: bool
  }
)

;; Private Functions

(define-private (calculate-response-rate (responses uint) (total-sent uint))
  (if (is-eq total-sent u0)
    u0
    (/ (* responses u100) total-sent)
  )
)

(define-private (adjust-frequency-based-on-response (current-freq uint) (response-rate uint))
  (if (>= response-rate u80)
    (if (< (+ current-freq u10) max-frequency)
      (+ current-freq u10)
      max-frequency)
    (if (<= response-rate u30)
      (if (> (- current-freq u20) min-frequency)
        (- current-freq u20)
        min-frequency)
      current-freq
    )
  )
)

(define-private (calculate-next-reminder (last-sent uint) (frequency uint))
  (+ last-sent frequency)
)

(define-private (get-priority-multiplier (priority uint))
  (if (<= priority u1)
    u150
    (if (<= priority u3)
      u100
      u80
    )
  )
)

;; Public Functions

(define-public (create-reminder
  (title (string-ascii 100))
  (message (string-ascii 500))
  (frequency uint)
  (priority uint)
)
  (let
    (
      (reminder-id (+ (var-get reminder-nonce) u1))
      (current-height stacks-block-height)
    )
    (asserts! (and (>= frequency min-frequency) (<= frequency max-frequency)) err-invalid-params)
    (asserts! (and (>= priority u1) (<= priority u5)) err-invalid-params)
    
    (map-set reminders
      { reminder-id: reminder-id }
      {
        owner: tx-sender,
        title: title,
        message: message,
        frequency: frequency,
        last-sent: current-height,
        next-scheduled: (+ current-height frequency),
        priority: priority,
        active: true,
        created-at: current-height,
        total-sent: u0,
        response-count: u0,
        response-rate: u0
      }
    )
    
    (map-set user-reminders
      { user: tx-sender, reminder-id: reminder-id }
      { subscribed: true }
    )
    
    (map-set reminder-settings
      { reminder-id: reminder-id }
      {
        escalate-on-miss: false,
        max-escalation-level: u3,
        current-escalation: u0,
        snooze-count: u0,
        auto-adjust-frequency: true
      }
    )
    
    (match (map-get? user-stats { user: tx-sender })
      stats (map-set user-stats
        { user: tx-sender }
        {
          total-reminders: (+ (get total-reminders stats) u1),
          active-reminders: (+ (get active-reminders stats) u1),
          total-responses: (get total-responses stats),
          preferred-frequency: (get preferred-frequency stats)
        }
      )
      (map-set user-stats
        { user: tx-sender }
        {
          total-reminders: u1,
          active-reminders: u1,
          total-responses: u0,
          preferred-frequency: default-frequency
        }
      )
    )
    
    (var-set reminder-nonce reminder-id)
    (var-set total-reminders-created (+ (var-get total-reminders-created) u1))
    
    (ok reminder-id)
  )
)

(define-public (trigger-reminder (reminder-id uint))
  (let
    (
      (reminder (unwrap! (map-get? reminders { reminder-id: reminder-id }) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (get active reminder) err-reminder-inactive)
    (asserts! (>= current-height (get next-scheduled reminder)) err-too-soon)
    
    (let
      (
        (new-total-sent (+ (get total-sent reminder) u1))
        (new-next (calculate-next-reminder current-height (get frequency reminder)))
      )
      (map-set reminders
        { reminder-id: reminder-id }
        (merge reminder {
          last-sent: current-height,
          next-scheduled: new-next,
          total-sent: new-total-sent,
          response-rate: (calculate-response-rate (get response-count reminder) new-total-sent)
        })
      )
      
      (var-set total-reminders-sent (+ (var-get total-reminders-sent) u1))
      (ok true)
    )
  )
)

(define-public (log-response
  (reminder-id uint)
  (response-type (string-ascii 20))
  (user-note (optional (string-ascii 200)))
)
  (let
    (
      (reminder (unwrap! (map-get? reminders { reminder-id: reminder-id }) err-not-found))
      (current-height stacks-block-height)
      (response-id (+ (get response-count reminder) u1))
    )
    (asserts! (is-eq (get owner reminder) tx-sender) err-unauthorized)
    (asserts! (get active reminder) err-reminder-inactive)
    
    (map-set reminder-responses
      { reminder-id: reminder-id, response-id: response-id }
      {
        timestamp: current-height,
        response-type: response-type,
        user-note: user-note
      }
    )
    
    (let
      (
        (new-response-count (+ (get response-count reminder) u1))
        (new-rate (calculate-response-rate new-response-count (get total-sent reminder)))
      )
      (map-set reminders
        { reminder-id: reminder-id }
        (merge reminder {
          response-count: new-response-count,
          response-rate: new-rate
        })
      )
    )
    
    (match (map-get? user-stats { user: tx-sender })
      stats (begin
        (map-set user-stats
          { user: tx-sender }
          (merge stats {
            total-responses: (+ (get total-responses stats) u1)
          })
        )
        true
      )
      false
    )
    
    (var-set total-responses-logged (+ (var-get total-responses-logged) u1))
    (ok true)
  )
)

(define-public (update-frequency (reminder-id uint) (new-frequency uint))
  (let
    (
      (reminder (unwrap! (map-get? reminders { reminder-id: reminder-id }) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get owner reminder) tx-sender) err-unauthorized)
    (asserts! (and (>= new-frequency min-frequency) (<= new-frequency max-frequency)) err-invalid-params)
    
    (map-set reminders
      { reminder-id: reminder-id }
      (merge reminder {
        frequency: new-frequency,
        next-scheduled: (+ current-height new-frequency)
      })
    )
    
    (ok true)
  )
)

(define-public (auto-adjust-frequency (reminder-id uint))
  (let
    (
      (reminder (unwrap! (map-get? reminders { reminder-id: reminder-id }) err-not-found))
      (settings (unwrap! (map-get? reminder-settings { reminder-id: reminder-id }) err-not-found))
    )
    (asserts! (is-eq (get owner reminder) tx-sender) err-unauthorized)
    (asserts! (get auto-adjust-frequency settings) err-invalid-params)
    
    (let
      (
        (current-freq (get frequency reminder))
        (response-rate (get response-rate reminder))
        (new-freq (adjust-frequency-based-on-response current-freq response-rate))
      )
      (map-set reminders
        { reminder-id: reminder-id }
        (merge reminder {
          frequency: new-freq,
          next-scheduled: (+ stacks-block-height new-freq)
        })
      )
      (ok new-freq)
    )
  )
)

(define-public (pause-reminder (reminder-id uint))
  (let
    (
      (reminder (unwrap! (map-get? reminders { reminder-id: reminder-id }) err-not-found))
    )
    (asserts! (is-eq (get owner reminder) tx-sender) err-unauthorized)
    (asserts! (get active reminder) err-reminder-inactive)
    
    (map-set reminders
      { reminder-id: reminder-id }
      (merge reminder { active: false })
    )
    
    (match (map-get? user-stats { user: tx-sender })
      stats (begin
        (map-set user-stats
          { user: tx-sender }
          (merge stats {
            active-reminders: (- (get active-reminders stats) u1)
          })
        )
        true
      )
      false
    )
    
    (ok true)
  )
)

(define-public (resume-reminder (reminder-id uint))
  (let
    (
      (reminder (unwrap! (map-get? reminders { reminder-id: reminder-id }) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get owner reminder) tx-sender) err-unauthorized)
    (asserts! (not (get active reminder)) err-invalid-params)
    
    (map-set reminders
      { reminder-id: reminder-id }
      (merge reminder {
        active: true,
        last-sent: current-height,
        next-scheduled: (+ current-height (get frequency reminder))
      })
    )
    
    (match (map-get? user-stats { user: tx-sender })
      stats (begin
        (map-set user-stats
          { user: tx-sender }
          (merge stats {
            active-reminders: (+ (get active-reminders stats) u1)
          })
        )
        true
      )
      false
    )
    
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-reminder (reminder-id uint))
  (ok (map-get? reminders { reminder-id: reminder-id }))
)

(define-read-only (get-reminder-status (reminder-id uint))
  (match (map-get? reminders { reminder-id: reminder-id })
    reminder (ok (get active reminder))
    err-not-found
  )
)

(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats { user: user }))
)

(define-read-only (get-reminder-settings (reminder-id uint))
  (ok (map-get? reminder-settings { reminder-id: reminder-id }))
)

(define-read-only (is-reminder-due (reminder-id uint))
  (match (map-get? reminders { reminder-id: reminder-id })
    reminder (ok (>= stacks-block-height (get next-scheduled reminder)))
    err-not-found
  )
)

(define-read-only (get-next-reminder-time (reminder-id uint))
  (match (map-get? reminders { reminder-id: reminder-id })
    reminder (ok (get next-scheduled reminder))
    err-not-found
  )
)

(define-read-only (get-global-stats)
  (ok {
    total-created: (var-get total-reminders-created),
    total-sent: (var-get total-reminders-sent),
    total-responses: (var-get total-responses-logged)
  })
)
