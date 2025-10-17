;; social-connection-registry
;; Community relationship building platform - Social Connection Registry
;; Tracks community events, neighbor introductions, friendship circles, and social support networks

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_EVENT_NOT_FOUND (err u101))
(define-constant ERR_USER_NOT_FOUND (err u102))
(define-constant ERR_ALREADY_REGISTERED (err u103))
(define-constant ERR_INVALID_INPUT (err u104))
(define-constant ERR_EVENT_FULL (err u105))
(define-constant ERR_EVENT_ENDED (err u106))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u107))

;; Data Variables
(define-data-var event-id-counter uint u0)
(define-data-var connection-id-counter uint u0)
(define-data-var platform-fee uint u100) ;; Platform fee in basis points (1%)

;; Data Maps
(define-map events
  uint
  {
    organizer: principal,
    title: (string-utf8 100),
    description: (string-utf8 500),
    location: (string-utf8 100),
    event-type: (string-utf8 50),
    start-time: uint,
    end-time: uint,
    max-participants: uint,
    current-participants: uint,
    min-reputation: uint,
    reward-per-participant: uint,
    status: (string-utf8 20),
    created-at: uint
  }
)

(define-map event-participants
  { event-id: uint, participant: principal }
  {
    registered-at: uint,
    attended: bool,
    rating-given: uint,
    feedback: (string-utf8 200)
  }
)

(define-map user-profiles
  principal
  {
    name: (string-utf8 50),
    bio: (string-utf8 200),
    reputation-score: uint,
    events-organized: uint,
    events-attended: uint,
    total-connections: uint,
    join-date: uint,
    is-verified: bool,
    location: (string-utf8 100)
  }
)

(define-map social-connections
  uint
  {
    user1: principal,
    user2: principal,
    connection-strength: uint,
    connection-type: (string-utf8 50),
    created-at: uint,
    last-interaction: uint,
    mutual-events: uint
  }
)

(define-map user-connections
  { user: principal, connection-id: uint }
  bool
)

(define-map event-ratings
  { event-id: uint, rater: principal }
  {
    rating: uint,
    comment: (string-utf8 200),
    rated-at: uint
  }
)

(define-map community-metrics
  (string-utf8 50)
  uint
)

;; Private Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (user-exists (user principal))
  (is-some (map-get? user-profiles user))
)

(define-private (event-exists (event-id uint))
  (is-some (map-get? events event-id))
)

(define-private (calculate-reputation-reward (event-type (string-utf8 50)) (participants uint))
  (if (is-eq event-type u"community-service")
    (* participants u50)
    (if (is-eq event-type u"social-gathering")
      (* participants u30)
      (* participants u20)
    )
  )
)

(define-private (update-community-metrics (metric (string-utf8 50)) (increment uint))
  (let ((current-value (default-to u0 (map-get? community-metrics metric))))
    (map-set community-metrics metric (+ current-value increment))
  )
)

(define-private (create-mutual-connection (user1 principal) (user2 principal) (connection-type (string-utf8 50)))
  (let (
    (connection-id (+ (var-get connection-id-counter) u1))
    (current-time burn-block-height)
  )
    (var-set connection-id-counter connection-id)
    (map-set social-connections connection-id {
      user1: user1,
      user2: user2,
      connection-strength: u1,
      connection-type: connection-type,
      created-at: current-time,
      last-interaction: current-time,
      mutual-events: u1
    })
    (map-set user-connections { user: user1, connection-id: connection-id } true)
    (map-set user-connections { user: user2, connection-id: connection-id } true)
    (ok connection-id)
  )
)

;; Public Functions

;; Initialize user profile
(define-public (create-user-profile (name (string-utf8 50)) (bio (string-utf8 200)) (location (string-utf8 100)))
  (let (
    (current-time burn-block-height)
  )
    (asserts! (not (user-exists tx-sender)) ERR_ALREADY_REGISTERED)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (map-set user-profiles tx-sender {
      name: name,
      bio: bio,
      reputation-score: u100,
      events-organized: u0,
      events-attended: u0,
      total-connections: u0,
      join-date: current-time,
      is-verified: false,
      location: location
    })
    (update-community-metrics u"total-users" u1)
    (ok true)
  )
)

;; Create community event
(define-public (create-event 
  (title (string-utf8 100)) 
  (description (string-utf8 500))
  (location (string-utf8 100))
  (event-type (string-utf8 50))
  (start-time uint)
  (end-time uint)
  (max-participants uint)
  (min-reputation uint)
  (reward-per-participant uint)
)
  (let (
    (event-id (+ (var-get event-id-counter) u1))
    (current-time burn-block-height)
    (user-profile (unwrap! (map-get? user-profiles tx-sender) ERR_USER_NOT_FOUND))
  )
    (asserts! (>= (get reputation-score user-profile) u50) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (> max-participants u0) ERR_INVALID_INPUT)
    (asserts! (> start-time current-time) ERR_INVALID_INPUT)
    (asserts! (> end-time start-time) ERR_INVALID_INPUT)
    
    (var-set event-id-counter event-id)
    (map-set events event-id {
      organizer: tx-sender,
      title: title,
      description: description,
      location: location,
      event-type: event-type,
      start-time: start-time,
      end-time: end-time,
      max-participants: max-participants,
      current-participants: u0,
      min-reputation: min-reputation,
      reward-per-participant: reward-per-participant,
      status: u"active",
      created-at: current-time
    })
    
    ;; Update organizer profile
    (map-set user-profiles tx-sender 
      (merge user-profile { events-organized: (+ (get events-organized user-profile) u1) })
    )
    
    (update-community-metrics u"total-events" u1)
    (ok event-id)
  )
)

;; Register for event
(define-public (register-for-event (event-id uint))
  (let (
    (event-data (unwrap! (map-get? events event-id) ERR_EVENT_NOT_FOUND))
    (user-profile (unwrap! (map-get? user-profiles tx-sender) ERR_USER_NOT_FOUND))
    (current-time burn-block-height)
  )
    (asserts! (is-eq (get status event-data) u"active") ERR_EVENT_ENDED)
    (asserts! (< (get current-participants event-data) (get max-participants event-data)) ERR_EVENT_FULL)
    (asserts! (>= (get reputation-score user-profile) (get min-reputation event-data)) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (> (get start-time event-data) current-time) ERR_INVALID_INPUT)
    (asserts! (is-none (map-get? event-participants { event-id: event-id, participant: tx-sender })) ERR_ALREADY_REGISTERED)
    
    ;; Register participant
    (map-set event-participants { event-id: event-id, participant: tx-sender } {
      registered-at: current-time,
      attended: false,
      rating-given: u0,
      feedback: u""
    })
    
    ;; Update event participant count
    (map-set events event-id 
      (merge event-data { current-participants: (+ (get current-participants event-data) u1) })
    )
    
    (ok true)
  )
)

;; Mark attendance
(define-public (mark-attendance (event-id uint) (participant principal))
  (let (
    (event-data (unwrap! (map-get? events event-id) ERR_EVENT_NOT_FOUND))
    (participant-data (unwrap! (map-get? event-participants { event-id: event-id, participant: participant }) ERR_USER_NOT_FOUND))
    (user-profile (unwrap! (map-get? user-profiles participant) ERR_USER_NOT_FOUND))
    (current-time burn-block-height)
  )
    (asserts! (or (is-eq tx-sender (get organizer event-data)) (is-contract-owner)) ERR_UNAUTHORIZED)
    (asserts! (and (>= current-time (get start-time event-data)) (<= current-time (get end-time event-data))) ERR_INVALID_INPUT)
    
    ;; Mark as attended
    (map-set event-participants { event-id: event-id, participant: participant }
      (merge participant-data { attended: true })
    )
    
    ;; Update user profile
    (map-set user-profiles participant 
      (merge user-profile { 
        events-attended: (+ (get events-attended user-profile) u1),
        reputation-score: (+ (get reputation-score user-profile) 
          (calculate-reputation-reward (get event-type event-data) u1))
      })
    )
    
    (update-community-metrics u"total-attendances" u1)
    (ok true)
  )
)

;; Rate event
(define-public (rate-event (event-id uint) (rating uint) (comment (string-utf8 200)))
  (let (
    (event-data (unwrap! (map-get? events event-id) ERR_EVENT_NOT_FOUND))
    (participant-data (unwrap! (map-get? event-participants { event-id: event-id, participant: tx-sender }) ERR_USER_NOT_FOUND))
    (current-time burn-block-height)
  )
    (asserts! (get attended participant-data) ERR_UNAUTHORIZED)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_INPUT)
    (asserts! (> current-time (get end-time event-data)) ERR_INVALID_INPUT)
    
    (map-set event-ratings { event-id: event-id, rater: tx-sender } {
      rating: rating,
      comment: comment,
      rated-at: current-time
    })
    
    (ok true)
  )
)

;; Create social connection
(define-public (connect-users (user2 principal) (connection-type (string-utf8 50)))
  (let (
    (user1-profile (unwrap! (map-get? user-profiles tx-sender) ERR_USER_NOT_FOUND))
    (user2-profile (unwrap! (map-get? user-profiles user2) ERR_USER_NOT_FOUND))
  )
    (asserts! (not (is-eq tx-sender user2)) ERR_INVALID_INPUT)
    (asserts! (user-exists tx-sender) ERR_USER_NOT_FOUND)
    (asserts! (user-exists user2) ERR_USER_NOT_FOUND)
    
    (let ((connection-id (unwrap! (create-mutual-connection tx-sender user2 connection-type) ERR_INVALID_INPUT)))
      ;; Update both users' connection counts
      (map-set user-profiles tx-sender 
        (merge user1-profile { total-connections: (+ (get total-connections user1-profile) u1) })
      )
      (map-set user-profiles user2 
        (merge user2-profile { total-connections: (+ (get total-connections user2-profile) u1) })
      )
      (update-community-metrics u"total-connections" u1)
      (ok connection-id)
    )
  )
)

;; Admin function to verify users
(define-public (verify-user (user principal))
  (let (
    (user-profile (unwrap! (map-get? user-profiles user) ERR_USER_NOT_FOUND))
  )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (map-set user-profiles user 
      (merge user-profile { is-verified: true })
    )
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-event (event-id uint))
  (map-get? events event-id)
)

(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles user)
)

(define-read-only (get-event-participants (event-id uint) (participant principal))
  (map-get? event-participants { event-id: event-id, participant: participant })
)

(define-read-only (get-social-connection (connection-id uint))
  (map-get? social-connections connection-id)
)

(define-read-only (get-event-rating (event-id uint) (rater principal))
  (map-get? event-ratings { event-id: event-id, rater: rater })
)

(define-read-only (get-community-metrics (metric (string-utf8 50)))
  (default-to u0 (map-get? community-metrics metric))
)

(define-read-only (get-event-count)
  (var-get event-id-counter)
)

(define-read-only (get-connection-count)
  (var-get connection-id-counter)
)
