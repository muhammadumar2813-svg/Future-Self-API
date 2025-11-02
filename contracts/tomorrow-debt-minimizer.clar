;; Tomorrow Debt Minimizer
;; Prices procrastination using dynamic pain forecasting
;; Helps users understand the real cost of delaying tasks

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-params (err u104))
(define-constant err-task-completed (err u105))
(define-constant err-deadline-passed (err u106))

;; Data Variables
(define-data-var task-nonce uint u0)
(define-data-var base-penalty-rate uint u100) ;; Base penalty per block delayed
(define-data-var total-tasks-created uint u0)
(define-data-var total-tasks-completed uint u0)

;; Data Maps
(define-map tasks
  { task-id: uint }
  {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    deadline: uint,
    importance: uint, ;; 1-10 scale
    urgency: uint, ;; 1-10 scale
    status: (string-ascii 20),
    created-at: uint,
    completed-at: (optional uint),
    penalty-rate: uint,
    accumulated-debt: uint
  }
)

(define-map user-tasks
  { user: principal, task-id: uint }
  { active: bool }
)

(define-map user-debt-balance
  { user: principal }
  { total-debt: uint, tasks-count: uint }
)

(define-map task-history
  { task-id: uint, event-type: (string-ascii 20) }
  { timestamp: uint, details: (string-ascii 200) }
)

;; Private Functions

(define-private (calculate-urgency-multiplier (urgency uint))
  (if (<= urgency u3)
    u100
    (if (<= urgency u6)
      u150
      (if (<= urgency u8)
        u200
        u300
      )
    )
  )
)

(define-private (calculate-importance-multiplier (importance uint))
  (if (<= importance u3)
    u100
    (if (<= importance u6)
      u150
      (if (<= importance u8)
        u200
        u250
      )
    )
  )
)

(define-private (calculate-dynamic-penalty-rate (importance uint) (urgency uint))
  (let
    (
      (base-rate (var-get base-penalty-rate))
      (importance-mult (calculate-importance-multiplier importance))
      (urgency-mult (calculate-urgency-multiplier urgency))
    )
    (/ (* (* base-rate importance-mult) urgency-mult) u10000)
  )
)

(define-private (calculate-delay-blocks (deadline uint) (current-block uint))
  (if (> current-block deadline)
    (- current-block deadline)
    u0
  )
)

;; Public Functions

(define-public (register-task 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (deadline uint)
  (importance uint)
  (urgency uint)
)
  (let
    (
      (task-id (+ (var-get task-nonce) u1))
      (penalty-rate (calculate-dynamic-penalty-rate importance urgency))
      (current-height stacks-block-height)
    )
    (asserts! (and (>= importance u1) (<= importance u10)) err-invalid-params)
    (asserts! (and (>= urgency u1) (<= urgency u10)) err-invalid-params)
    (asserts! (> deadline current-height) err-invalid-params)
    
    (map-set tasks
      { task-id: task-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        deadline: deadline,
        importance: importance,
        urgency: urgency,
        status: "active",
        created-at: current-height,
        completed-at: none,
        penalty-rate: penalty-rate,
        accumulated-debt: u0
      }
    )
    
    (map-set user-tasks
      { user: tx-sender, task-id: task-id }
      { active: true }
    )
    
    (match (map-get? user-debt-balance { user: tx-sender })
      balance (map-set user-debt-balance
        { user: tx-sender }
        { 
          total-debt: (get total-debt balance),
          tasks-count: (+ (get tasks-count balance) u1)
        }
      )
      (map-set user-debt-balance
        { user: tx-sender }
        { total-debt: u0, tasks-count: u1 }
      )
    )
    
    (var-set task-nonce task-id)
    (var-set total-tasks-created (+ (var-get total-tasks-created) u1))
    
    (ok task-id)
  )
)

(define-public (calculate-current-penalty (task-id uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
      (current-height stacks-block-height)
      (deadline (get deadline task))
      (penalty-rate (get penalty-rate task))
      (delay-blocks (calculate-delay-blocks deadline current-height))
    )
    (asserts! (is-eq (get creator task) tx-sender) err-unauthorized)
    (ok (* delay-blocks penalty-rate))
  )
)

(define-public (update-task-debt (task-id uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
      (current-penalty (unwrap! (calculate-current-penalty task-id) err-unauthorized))
      (creator (get creator task))
    )
    (asserts! (is-eq (get status task) "active") err-task-completed)
    
    (map-set tasks
      { task-id: task-id }
      (merge task { accumulated-debt: current-penalty })
    )
    
    (match (map-get? user-debt-balance { user: creator })
      balance (begin
        (map-set user-debt-balance
          { user: creator }
          {
            total-debt: (+ (- (get total-debt balance) (get accumulated-debt task)) current-penalty),
            tasks-count: (get tasks-count balance)
          }
        )
        true
      )
      false
    )
    
    (ok current-penalty)
  )
)

(define-public (complete-task (task-id uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get creator task) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status task) "active") err-task-completed)
    
    (try! (update-task-debt task-id))
    
    (map-set tasks
      { task-id: task-id }
      (merge task {
        status: "completed",
        completed-at: (some current-height)
      })
    )
    
    (map-set user-tasks
      { user: tx-sender, task-id: task-id }
      { active: false }
    )
    
    (var-set total-tasks-completed (+ (var-get total-tasks-completed) u1))
    
    (ok true)
  )
)

(define-public (extend-deadline (task-id uint) (new-deadline uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get creator task) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status task) "active") err-task-completed)
    (asserts! (> new-deadline current-height) err-invalid-params)
    
    (try! (update-task-debt task-id))
    
    (map-set tasks
      { task-id: task-id }
      (merge task { deadline: new-deadline })
    )
    
    (ok true)
  )
)

(define-public (cancel-task (task-id uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
    )
    (asserts! (is-eq (get creator task) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status task) "active") err-task-completed)
    
    (map-set tasks
      { task-id: task-id }
      (merge task { status: "cancelled" })
    )
    
    (map-set user-tasks
      { user: tx-sender, task-id: task-id }
      { active: false }
    )
    
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-task (task-id uint))
  (ok (map-get? tasks { task-id: task-id }))
)

(define-read-only (get-task-status (task-id uint))
  (match (map-get? tasks { task-id: task-id })
    task (ok (get status task))
    err-not-found
  )
)

(define-read-only (get-user-debt-balance (user principal))
  (ok (map-get? user-debt-balance { user: user }))
)

(define-read-only (is-task-overdue (task-id uint))
  (match (map-get? tasks { task-id: task-id })
    task (ok (> stacks-block-height (get deadline task)))
    err-not-found
  )
)

(define-read-only (get-total-stats)
  (ok {
    total-created: (var-get total-tasks-created),
    total-completed: (var-get total-tasks-completed),
    base-penalty-rate: (var-get base-penalty-rate)
  })
)

(define-read-only (forecast-penalty (task-id uint) (blocks-ahead uint))
  (match (map-get? tasks { task-id: task-id })
    task (let
      (
        (future-height (+ stacks-block-height blocks-ahead))
        (deadline (get deadline task))
        (penalty-rate (get penalty-rate task))
        (future-delay (calculate-delay-blocks deadline future-height))
      )
      (ok (* future-delay penalty-rate))
    )
    err-not-found
  )
)
