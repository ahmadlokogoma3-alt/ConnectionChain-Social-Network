;; isolation-prevention-coordinator
;; Community relationship building platform - Isolation Prevention Coordinator
;; Identifies socially isolated residents, coordinates check-in programs, and facilitates social reintegration

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_RESIDENT_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_REGISTERED (err u202))
(define-constant ERR_INVALID_INPUT (err u203))
(define-constant ERR_ASSESSMENT_NOT_FOUND (err u204))
(define-constant ERR_SUPPORT_PLAN_NOT_FOUND (err u205))
(define-constant ERR_INSUFFICIENT_PERMISSION (err u206))
(define-constant ERR_CHECKIN_NOT_DUE (err u207))
(define-constant ERR_VOLUNTEER_NOT_FOUND (err u208))

;; Risk levels
(define-constant RISK_LOW u1)
(define-constant RISK_MODERATE u2)
(define-constant RISK_HIGH u3)
(define-constant RISK_CRITICAL u4)

;; Support status levels
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_INACTIVE u2)
(define-constant STATUS_COMPLETED u3)
(define-constant STATUS_EMERGENCY u4)

;; Data Variables
(define-data-var assessment-id-counter uint u0)
(define-data-var support-plan-id-counter uint u0)
(define-data-var checkin-id-counter uint u0)
(define-data-var volunteer-id-counter uint u0)
(define-data-var emergency-threshold uint u7) ;; Days without contact before emergency

;; Data Maps
(define-map resident-profiles
  principal
  {
    name: (string-utf8 50),
    age: uint,
    address: (string-utf8 100),
    emergency-contact: (string-utf8 100),
    medical-notes: (string-utf8 200),
    mobility-level: uint,
    communication-preference: (string-utf8 50),
    registered-at: uint,
    last-contact: uint,
    current-risk-level: uint,
    total-checkins: uint,
    is-active: bool
  }
)

(define-map isolation-assessments
  uint
  {
    resident: principal,
    assessor: principal,
    risk-score: uint,
    social-connections: uint,
    family-support: uint,
    health-status: uint,
    mobility-score: uint,
    mental-health-score: uint,
    financial-stability: uint,
    community-engagement: uint,
    assessment-notes: (string-utf8 500),
    assessment-date: uint,
    next-review-date: uint,
    recommendations: (string-utf8 300)
  }
)

(define-map support-plans
  uint
  {
    resident: principal,
    coordinator: principal,
    plan-type: (string-utf8 50),
    objectives: (string-utf8 300),
    intervention-frequency: uint,
    assigned-volunteers: uint,
    start-date: uint,
    target-end-date: uint,
    status: uint,
    progress-notes: (string-utf8 400),
    success-metrics: (string-utf8 200),
    created-at: uint,
    last-updated: uint
  }
)

(define-map checkin-records
  uint
  {
    resident: principal,
    volunteer: principal,
    checkin-type: (string-utf8 50),
    interaction-quality: uint,
    resident-mood: uint,
    concerns-noted: bool,
    concern-details: (string-utf8 300),
    activities-discussed: (string-utf8 200),
    next-checkin-scheduled: uint,
    duration-minutes: uint,
    checkin-date: uint,
    follow-up-required: bool
  }
)

(define-map volunteer-network
  uint
  {
    volunteer: principal,
    name: (string-utf8 50),
    specialization: (string-utf8 100),
    availability-hours: uint,
    max-residents: uint,
    current-assignments: uint,
    total-checkins-completed: uint,
    average-rating: uint,
    certification-level: uint,
    join-date: uint,
    is-verified: bool,
    contact-methods: (string-utf8 100)
  }
)

(define-map resident-assignments
  { resident: principal, volunteer: principal }
  {
    assigned-date: uint,
    assignment-type: (string-utf8 50),
    frequency: uint,
    last-interaction: uint,
    relationship-strength: uint,
    is-active: bool
  }
)

(define-map emergency-alerts
  { resident: principal, alert-date: uint }
  {
    alert-type: (string-utf8 50),
    severity: uint,
    responding-volunteer: (optional principal),
    response-time: (optional uint),
    resolution-status: (string-utf8 50),
    notes: (string-utf8 300),
    created-at: uint,
    resolved-at: (optional uint)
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

(define-private (resident-exists (resident principal))
  (is-some (map-get? resident-profiles resident))
)

(define-private (volunteer-exists (volunteer principal))
  (is-some (map-get? volunteer-network (get-volunteer-id volunteer)))
)

(define-private (get-volunteer-id (volunteer principal))
  ;; Simplified: in real implementation, would maintain volunteer-to-id mapping
  u1
)

(define-private (calculate-risk-level (assessment-data (tuple (social-connections uint) (family-support uint) (health-status uint) (mobility-score uint) (mental-health-score uint))))
  (let (
    (total-score (+ (+ (+ (get social-connections assessment-data) (get family-support assessment-data)) 
                      (+ (get health-status assessment-data) (get mobility-score assessment-data)))
                    (get mental-health-score assessment-data)))
  )
    (if (<= total-score u10)
      RISK_CRITICAL
      (if (<= total-score u20)
        RISK_HIGH
        (if (<= total-score u30)
          RISK_MODERATE
          RISK_LOW
        )
      )
    )
  )
)

(define-private (update-metrics (metric (string-utf8 50)) (increment uint))
  (let ((current-value (default-to u0 (map-get? community-metrics metric))))
    (map-set community-metrics metric (+ current-value increment))
  )
)

(define-private (days-since-last-contact (resident principal))
  (let (
    (profile (unwrap! (map-get? resident-profiles resident) u0))
    (current-time burn-block-height)
    (last-contact (get last-contact profile))
  )
    (/ (- current-time last-contact) u86400) ;; Convert to days
  )
)

;; Public Functions

;; Register resident for isolation prevention services
(define-public (register-resident 
  (name (string-utf8 50))
  (age uint)
  (address (string-utf8 100))
  (emergency-contact (string-utf8 100))
  (medical-notes (string-utf8 200))
  (mobility-level uint)
  (communication-preference (string-utf8 50))
)
  (let (
    (current-time burn-block-height)
  )
    (asserts! (not (resident-exists tx-sender)) ERR_ALREADY_REGISTERED)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (and (>= age u18) (<= age u120)) ERR_INVALID_INPUT)
    (asserts! (and (>= mobility-level u1) (<= mobility-level u5)) ERR_INVALID_INPUT)
    
    (map-set resident-profiles tx-sender {
      name: name,
      age: age,
      address: address,
      emergency-contact: emergency-contact,
      medical-notes: medical-notes,
      mobility-level: mobility-level,
      communication-preference: communication-preference,
      registered-at: current-time,
      last-contact: current-time,
      current-risk-level: RISK_LOW,
      total-checkins: u0,
      is-active: true
    })
    
    (update-metrics u"total-residents" u1)
    (ok true)
  )
)

;; Conduct isolation risk assessment
(define-public (conduct-assessment
  (resident principal)
  (social-connections uint)
  (family-support uint)
  (health-status uint)
  (mobility-score uint)
  (mental-health-score uint)
  (financial-stability uint)
  (community-engagement uint)
  (assessment-notes (string-utf8 500))
  (recommendations (string-utf8 300))
)
  (let (
    (assessment-id (+ (var-get assessment-id-counter) u1))
    (current-time burn-block-height)
    (resident-profile (unwrap! (map-get? resident-profiles resident) ERR_RESIDENT_NOT_FOUND))
    (risk-score (+ (+ (+ social-connections family-support) (+ health-status mobility-score)) 
                  (+ mental-health-score (+ financial-stability community-engagement))))
    (risk-level (calculate-risk-level { social-connections: social-connections, family-support: family-support, health-status: health-status, mobility-score: mobility-score, mental-health-score: mental-health-score }))
  )
    (asserts! (resident-exists resident) ERR_RESIDENT_NOT_FOUND)
    (asserts! (or (is-contract-owner) (is-eq tx-sender resident)) ERR_UNAUTHORIZED)
    
    (var-set assessment-id-counter assessment-id)
    (map-set isolation-assessments assessment-id {
      resident: resident,
      assessor: tx-sender,
      risk-score: risk-score,
      social-connections: social-connections,
      family-support: family-support,
      health-status: health-status,
      mobility-score: mobility-score,
      mental-health-score: mental-health-score,
      financial-stability: financial-stability,
      community-engagement: community-engagement,
      assessment-notes: assessment-notes,
      assessment-date: current-time,
      next-review-date: (+ current-time u2592000), ;; 30 days later
      recommendations: recommendations
    })
    
    ;; Update resident's risk level
    (map-set resident-profiles resident
      (merge resident-profile { current-risk-level: risk-level })
    )
    
    (update-metrics u"total-assessments" u1)
    (if (>= risk-level RISK_HIGH)
      (update-metrics u"high-risk-residents" u1)
      true
    )
    
    (ok assessment-id)
  )
)

;; Create support plan
(define-public (create-support-plan
  (resident principal)
  (plan-type (string-utf8 50))
  (objectives (string-utf8 300))
  (intervention-frequency uint)
  (target-duration-days uint)
  (success-metrics (string-utf8 200))
)
  (let (
    (plan-id (+ (var-get support-plan-id-counter) u1))
    (current-time burn-block-height)
    (resident-profile (unwrap! (map-get? resident-profiles resident) ERR_RESIDENT_NOT_FOUND))
  )
    (asserts! (resident-exists resident) ERR_RESIDENT_NOT_FOUND)
    (asserts! (or (is-contract-owner) (>= (get current-risk-level resident-profile) RISK_MODERATE)) ERR_INSUFFICIENT_PERMISSION)
    (asserts! (> intervention-frequency u0) ERR_INVALID_INPUT)
    
    (var-set support-plan-id-counter plan-id)
    (map-set support-plans plan-id {
      resident: resident,
      coordinator: tx-sender,
      plan-type: plan-type,
      objectives: objectives,
      intervention-frequency: intervention-frequency,
      assigned-volunteers: u0,
      start-date: current-time,
      target-end-date: (+ current-time (* target-duration-days u86400)),
      status: STATUS_ACTIVE,
      progress-notes: u"",
      success-metrics: success-metrics,
      created-at: current-time,
      last-updated: current-time
    })
    
    (update-metrics u"active-support-plans" u1)
    (ok plan-id)
  )
)

;; Register volunteer
(define-public (register-volunteer
  (name (string-utf8 50))
  (specialization (string-utf8 100))
  (availability-hours uint)
  (max-residents uint)
  (contact-methods (string-utf8 100))
)
  (let (
    (volunteer-id (+ (var-get volunteer-id-counter) u1))
    (current-time burn-block-height)
  )
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (and (> availability-hours u0) (<= availability-hours u168)) ERR_INVALID_INPUT) ;; Max 168 hours per week
    (asserts! (and (> max-residents u0) (<= max-residents u20)) ERR_INVALID_INPUT)
    
    (var-set volunteer-id-counter volunteer-id)
    (map-set volunteer-network volunteer-id {
      volunteer: tx-sender,
      name: name,
      specialization: specialization,
      availability-hours: availability-hours,
      max-residents: max-residents,
      current-assignments: u0,
      total-checkins-completed: u0,
      average-rating: u0,
      certification-level: u1,
      join-date: current-time,
      is-verified: false,
      contact-methods: contact-methods
    })
    
    (update-metrics u"total-volunteers" u1)
    (ok volunteer-id)
  )
)

;; Record check-in interaction
(define-public (record-checkin
  (resident principal)
  (checkin-type (string-utf8 50))
  (interaction-quality uint)
  (resident-mood uint)
  (concerns-noted bool)
  (concern-details (string-utf8 300))
  (activities-discussed (string-utf8 200))
  (duration-minutes uint)
  (follow-up-required bool)
)
  (let (
    (checkin-id (+ (var-get checkin-id-counter) u1))
    (current-time burn-block-height)
    (resident-profile (unwrap! (map-get? resident-profiles resident) ERR_RESIDENT_NOT_FOUND))
  )
    (asserts! (resident-exists resident) ERR_RESIDENT_NOT_FOUND)
    (asserts! (and (>= interaction-quality u1) (<= interaction-quality u5)) ERR_INVALID_INPUT)
    (asserts! (and (>= resident-mood u1) (<= resident-mood u5)) ERR_INVALID_INPUT)
    
    (var-set checkin-id-counter checkin-id)
    (map-set checkin-records checkin-id {
      resident: resident,
      volunteer: tx-sender,
      checkin-type: checkin-type,
      interaction-quality: interaction-quality,
      resident-mood: resident-mood,
      concerns-noted: concerns-noted,
      concern-details: concern-details,
      activities-discussed: activities-discussed,
      next-checkin-scheduled: (+ current-time u604800), ;; 7 days later
      duration-minutes: duration-minutes,
      checkin-date: current-time,
      follow-up-required: follow-up-required
    })
    
    ;; Update resident's last contact
    (map-set resident-profiles resident
      (merge resident-profile { 
        last-contact: current-time,
        total-checkins: (+ (get total-checkins resident-profile) u1)
      })
    )
    
    (update-metrics u"total-checkins" u1)
    (ok checkin-id)
  )
)

;; Emergency alert system
(define-public (trigger-emergency-alert
  (resident principal)
  (alert-type (string-utf8 50))
  (severity uint)
  (notes (string-utf8 300))
)
  (let (
    (current-time burn-block-height)
    (resident-profile (unwrap! (map-get? resident-profiles resident) ERR_RESIDENT_NOT_FOUND))
  )
    (asserts! (resident-exists resident) ERR_RESIDENT_NOT_FOUND)
    (asserts! (and (>= severity u1) (<= severity u4)) ERR_INVALID_INPUT)
    
    (map-set emergency-alerts { resident: resident, alert-date: current-time } {
      alert-type: alert-type,
      severity: severity,
      responding-volunteer: none,
      response-time: none,
      resolution-status: u"pending",
      notes: notes,
      created-at: current-time,
      resolved-at: none
    })
    
    (update-metrics u"emergency-alerts" u1)
    (ok true)
  )
)

;; Admin functions
(define-public (verify-volunteer (volunteer-id uint))
  (let (
    (volunteer-data (unwrap! (map-get? volunteer-network volunteer-id) ERR_VOLUNTEER_NOT_FOUND))
  )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (map-set volunteer-network volunteer-id
      (merge volunteer-data { is-verified: true })
    )
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-resident-profile (resident principal))
  (map-get? resident-profiles resident)
)

(define-read-only (get-assessment (assessment-id uint))
  (map-get? isolation-assessments assessment-id)
)

(define-read-only (get-support-plan (plan-id uint))
  (map-get? support-plans plan-id)
)

(define-read-only (get-checkin-record (checkin-id uint))
  (map-get? checkin-records checkin-id)
)

(define-read-only (get-volunteer-info (volunteer-id uint))
  (map-get? volunteer-network volunteer-id)
)

(define-read-only (get-emergency-alert (resident principal) (alert-date uint))
  (map-get? emergency-alerts { resident: resident, alert-date: alert-date })
)

(define-read-only (get-community-metrics (metric (string-utf8 50)))
  (default-to u0 (map-get? community-metrics metric))
)

(define-read-only (get-assessment-count)
  (var-get assessment-id-counter)
)

(define-read-only (get-support-plan-count)
  (var-get support-plan-id-counter)
)

(define-read-only (get-volunteer-count)
  (var-get volunteer-id-counter)
)

(define-read-only (check-isolation-risk (resident principal))
  (let (
    (days-without-contact (days-since-last-contact resident))
    (resident-profile (unwrap! (map-get? resident-profiles resident) (err u"Resident not found")))
  )
    (ok {
      days-since-contact: days-without-contact,
      current-risk-level: (get current-risk-level resident-profile),
      requires-emergency-check: (> days-without-contact (var-get emergency-threshold))
    })
  )
)
