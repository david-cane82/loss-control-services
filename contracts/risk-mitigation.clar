;; Loss Control Services Smart Contract
;; Risk mitigation platform with facility inspections, hazard identification,
;; recommendation development, and follow-up tracking

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_FACILITY (err u101))
(define-constant ERR_INSPECTION_NOT_FOUND (err u102))
(define-constant ERR_INVALID_STATUS (err u103))
(define-constant ERR_RECOMMENDATION_NOT_FOUND (err u104))

(define-data-var inspection-counter uint u0)
(define-data-var recommendation-counter uint u0)
(define-data-var total-facilities uint u0)

(define-map facility-registry
  { facility-id: uint }
  {
    owner: principal,
    facility-type: (string-ascii 50),
    location: (string-ascii 100),
    risk-level: (string-ascii 20),
    registration-date: uint,
    last-inspection: (optional uint)
  }
)

(define-map inspection-reports
  { inspection-id: uint }
  {
    facility-id: uint,
    inspector: principal,
    inspection-date: uint,
    hazards-identified: uint,
    risk-score: uint,
    status: (string-ascii 20),
    completion-date: (optional uint)
  }
)

(define-map hazard-identifications
  { hazard-id: uint }
  {
    inspection-id: uint,
    hazard-type: (string-ascii 50),
    severity-level: uint,
    location-details: (string-ascii 100),
    immediate-action-required: bool
  }
)

(define-map safety-recommendations
  { recommendation-id: uint }
  {
    inspection-id: uint,
    recommendation-type: (string-ascii 50),
    priority-level: uint,
    estimated-cost: uint,
    implementation-deadline: uint,
    status: (string-ascii 20)
  }
)

(define-map follow-up-tracking
  { tracking-id: uint }
  {
    recommendation-id: uint,
    follow-up-date: uint,
    compliance-status: (string-ascii 20),
    notes: (string-ascii 200)
  }
)

(define-public (register-facility (facility-type (string-ascii 50)) (location (string-ascii 100)))
  (let ((facility-id (+ (var-get total-facilities) u1)))
    (asserts! (> (len facility-type) u0) ERR_INVALID_FACILITY)
    (asserts! (> (len location) u0) ERR_INVALID_FACILITY)
    
    (map-set facility-registry
      { facility-id: facility-id }
      {
        owner: tx-sender,
        facility-type: facility-type,
        location: location,
        risk-level: "pending-assessment",
        registration-date: stacks-block-height,
        last-inspection: none
      }
    )
    
    (var-set total-facilities facility-id)
    (ok facility-id)
  )
)

(define-public (schedule-inspection (facility-id uint))
  (let ((facility (unwrap! (map-get? facility-registry { facility-id: facility-id })
                           ERR_INVALID_FACILITY))
        (inspection-id (+ (var-get inspection-counter) u1)))
    
    (map-set inspection-reports
      { inspection-id: inspection-id }
      {
        facility-id: facility-id,
        inspector: tx-sender,
        inspection-date: stacks-block-height,
        hazards-identified: u0,
        risk-score: u0,
        status: "scheduled",
        completion-date: none
      }
    )
    
    (var-set inspection-counter inspection-id)
    (ok inspection-id)
  )
)

(define-public (conduct-inspection (inspection-id uint) (risk-score uint) (hazards-count uint))
  (let ((inspection (unwrap! (map-get? inspection-reports { inspection-id: inspection-id })
                             ERR_INSPECTION_NOT_FOUND)))
    (asserts! (is-eq (get inspector inspection) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status inspection) "scheduled") ERR_INVALID_STATUS)
    (asserts! (<= risk-score u100) ERR_INVALID_FACILITY)
    
    (map-set inspection-reports
      { inspection-id: inspection-id }
      (merge inspection {
        hazards-identified: hazards-count,
        risk-score: risk-score,
        status: "completed",
        completion-date: (some stacks-block-height)
      })
    )
    
    ;; Update facility risk level
    (let ((facility (unwrap! (map-get? facility-registry { facility-id: (get facility-id inspection) })
                             ERR_INVALID_FACILITY)))
      (map-set facility-registry
        { facility-id: (get facility-id inspection) }
        (merge facility {
          risk-level: (if (<= risk-score u30) "low"
                     (if (<= risk-score u70) "medium" "high")),
          last-inspection: (some stacks-block-height)
        })
      )
    )
    
    (ok risk-score)
  )
)

(define-public (create-recommendation (inspection-id uint) (recommendation-type (string-ascii 50)) 
                                    (priority-level uint) (estimated-cost uint) (deadline-days uint))
  (let ((recommendation-id (+ (var-get recommendation-counter) u1))
        (inspection (unwrap! (map-get? inspection-reports { inspection-id: inspection-id })
                            ERR_INSPECTION_NOT_FOUND)))
    (asserts! (is-eq (get inspector inspection) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status inspection) "completed") ERR_INVALID_STATUS)
    (asserts! (<= priority-level u5) ERR_INVALID_FACILITY)
    
    (map-set safety-recommendations
      { recommendation-id: recommendation-id }
      {
        inspection-id: inspection-id,
        recommendation-type: recommendation-type,
        priority-level: priority-level,
        estimated-cost: estimated-cost,
        implementation-deadline: (+ stacks-block-height (* deadline-days u144)),
        status: "pending"
      }
    )
    
    (var-set recommendation-counter recommendation-id)
    (ok recommendation-id)
  )
)

(define-public (update-recommendation-status (recommendation-id uint) (new-status (string-ascii 20)))
  (let ((recommendation (unwrap! (map-get? safety-recommendations { recommendation-id: recommendation-id })
                                ERR_RECOMMENDATION_NOT_FOUND))
        (inspection (unwrap! (map-get? inspection-reports { inspection-id: (get inspection-id recommendation) })
                            ERR_INSPECTION_NOT_FOUND))
        (facility (unwrap! (map-get? facility-registry { facility-id: (get facility-id inspection) })
                          ERR_INVALID_FACILITY)))
    
    (asserts! (is-eq tx-sender (get owner facility)) ERR_UNAUTHORIZED)
    
    (map-set safety-recommendations
      { recommendation-id: recommendation-id }
      (merge recommendation { status: new-status })
    )
    
    (ok true)
  )
)

(define-read-only (get-facility-details (facility-id uint))
  (map-get? facility-registry { facility-id: facility-id })
)

(define-read-only (get-inspection-report (inspection-id uint))
  (map-get? inspection-reports { inspection-id: inspection-id })
)

(define-read-only (get-recommendation-details (recommendation-id uint))
  (map-get? safety-recommendations { recommendation-id: recommendation-id })
)

(define-read-only (get-total-facilities)
  (var-get total-facilities)
)

(define-read-only (get-total-inspections)
  (var-get inspection-counter)
)
