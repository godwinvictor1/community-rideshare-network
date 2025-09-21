;; Safety Verification Contract
;; Comprehensive safety system for driver credentials and user ratings

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-unauthorized (err u302))
(define-constant err-invalid-input (err u303))
(define-constant err-already-verified (err u304))
(define-constant err-verification-expired (err u305))
(define-constant err-insufficient-rating (err u306))
(define-constant err-safety-violation (err u307))

;; Data Variables
(define-data-var min-driver-rating uint u350) ;; 3.5 stars minimum
(define-data-var license-verification-period uint u525600) ;; 1 year in blocks (assuming ~1 minute blocks)
(define-data-var insurance-verification-period uint u525600) ;; 1 year in blocks
(define-data-var vehicle-inspection-period uint u525600) ;; 1 year in blocks
(define-data-var next-verification-id uint u1)
(define-data-var next-incident-id uint u1)
(define-data-var safety-score-threshold uint u800) ;; 80% safety score minimum

;; Verification status constants
(define-constant verification-pending u1)
(define-constant verification-approved u2)
(define-constant verification-rejected u3)
(define-constant verification-expired u4)
(define-constant verification-suspended u5)

;; Driver license verification
(define-map driver-licenses
  { driver: principal }
  {
    license-number: (string-ascii 50),
    license-class: (string-ascii 10), ;; "A", "B", "C", "CDL"
    issue-state: (string-ascii 20),
    expiry-date: uint,
    verified-at: uint,
    verification-status: uint,
    verifier: (optional principal),
    restrictions: (list 5 (string-ascii 50)),
    points: uint, ;; Driving record points
    suspended: bool
  }
)

;; Insurance verification
(define-map insurance-policies
  { driver: principal }
  {
    policy-number: (string-ascii 50),
    provider: (string-ascii 100),
    coverage-amount: uint,
    liability-coverage: uint,
    comprehensive: bool,
    collision: bool,
    issue-date: uint,
    expiry-date: uint,
    verified-at: uint,
    verification-status: uint,
    verifier: (optional principal)
  }
)

;; Vehicle safety inspections
(define-map vehicle-inspections
  { driver: principal, vehicle-id: (string-ascii 50) }
  {
    vin: (string-ascii 17),
    make: (string-ascii 50),
    model: (string-ascii 50),
    year: uint,
    license-plate: (string-ascii 20),
    inspection-date: uint,
    expiry-date: uint,
    inspector-name: (string-ascii 100),
    inspector-license: (string-ascii 50),
    safety-rating: uint, ;; 1-100 score
    defects-found: (list 10 (string-ascii 100)),
    repairs-required: (list 10 (string-ascii 100)),
    passed: bool,
    verification-status: uint
  }
)

;; Background check results
(define-map background-checks
  { driver: principal }
  {
    check-date: uint,
    check-provider: (string-ascii 100),
    criminal-record: bool,
    driving-violations: uint, ;; Number of violations in last 5 years
    dui-convictions: uint,
    license-suspensions: uint,
    accident-history: uint, ;; Number of at-fault accidents
    risk-score: uint, ;; 1-1000, lower is better
    cleared: bool,
    verification-status: uint,
    verifier: (optional principal),
    notes: (optional (string-ascii 500))
  }
)

;; User rating system
(define-map user-ratings
  { user: principal }
  {
    total-rating: uint, ;; Sum of all ratings
    rating-count: uint,
    average-rating: uint, ;; Average * 100 (e.g., 450 = 4.5 stars)
    five-star-count: uint,
    four-star-count: uint,
    three-star-count: uint,
    two-star-count: uint,
    one-star-count: uint,
    last-rating-date: uint,
    flagged: bool
  }
)

;; Individual rating records
(define-map rating-records
  { rater: principal, rated: principal, trip-id: uint }
  {
    rating: uint, ;; 1-5 stars
    safety-rating: uint, ;; 1-5 stars for safety specifically
    punctuality: uint, ;; 1-5 stars
    communication: uint, ;; 1-5 stars
    vehicle-condition: (optional uint), ;; 1-5 stars (for drivers only)
    comments: (optional (string-ascii 300)),
    anonymous: bool,
    created-at: uint,
    verified-trip: bool
  }
)

;; Safety incident reporting
(define-map safety-incidents
  { incident-id: uint }
  {
    reporter: principal,
    reported-user: principal,
    trip-id: (optional uint),
    incident-type: (string-ascii 50), ;; "reckless-driving", "harassment", "vehicle-unsafe", "other"
    severity: uint, ;; 1-5, 5 being most severe
    description: (string-ascii 500),
    location: (optional { lat: int, lng: int }),
    witnesses: (list 3 principal),
    evidence-hash: (optional (buff 32)),
    reported-at: uint,
    investigation-status: uint,
    resolved: bool,
    resolution: (optional (string-ascii 300)),
    actions-taken: (list 5 (string-ascii 100))
  }
)

;; Emergency contacts system
(define-map emergency-contacts
  { user: principal }
  {
    primary-contact: { name: (string-ascii 100), phone: (string-ascii 20), relationship: (string-ascii 30) },
    secondary-contact: (optional { name: (string-ascii 100), phone: (string-ascii 20), relationship: (string-ascii 30) }),
    medical-info: (optional (string-ascii 200)),
    special-instructions: (optional (string-ascii 300)),
    consent-to-contact: bool,
    last-updated: uint
  }
)

;; Safety certifications and training
(define-map safety-certifications
  { driver: principal, certification-type: (string-ascii 50) }
  {
    certification-name: (string-ascii 100),
    issuing-organization: (string-ascii 100),
    issue-date: uint,
    expiry-date: uint,
    certificate-number: (string-ascii 50),
    verified: bool,
    verification-date: (optional uint),
    points-awarded: uint ;; Safety score points
  }
)

;; Driver safety scores
(define-map driver-safety-scores
  { driver: principal }
  {
    base-score: uint, ;; Starting score of 1000
    current-score: uint,
    rating-points: uint, ;; Points from user ratings
    training-points: uint, ;; Points from certifications
    incident-deductions: uint, ;; Points deducted from incidents
    bonus-points: uint, ;; Points from safe driving bonuses
    last-updated: uint,
    score-history: (list 10 { date: uint, score: uint, reason: (string-ascii 50) }),
    alerts: (list 5 (string-ascii 100))
  }
)

;; Private Functions

;; Generate unique IDs
(define-private (get-next-verification-id)
  (let ((current-id (var-get next-verification-id)))
    (var-set next-verification-id (+ current-id u1))
    current-id
  )
)

(define-private (get-next-incident-id)
  (let ((current-id (var-get next-incident-id)))
    (var-set next-incident-id (+ current-id u1))
    current-id
  )
)

;; Calculate average rating
(define-private (calculate-average-rating (total-rating uint) (rating-count uint))
  (if (> rating-count u0)
    (/ total-rating rating-count)
    u0
  )
)

;; Update user rating after new rating
(define-private (update-user-rating (user principal) (new-rating uint))
  (let ((current-rating (default-to
                          { total-rating: u0, rating-count: u0, average-rating: u0,
                            five-star-count: u0, four-star-count: u0, three-star-count: u0,
                            two-star-count: u0, one-star-count: u0, last-rating-date: u0, flagged: false }
                          (map-get? user-ratings { user: user }))))
    
    (map-set user-ratings
      { user: user }
      {
        total-rating: (+ (get total-rating current-rating) new-rating),
        rating-count: (+ (get rating-count current-rating) u1),
        average-rating: (calculate-average-rating (+ (get total-rating current-rating) new-rating) (+ (get rating-count current-rating) u1)),
        five-star-count: (if (is-eq new-rating u5) (+ (get five-star-count current-rating) u1) (get five-star-count current-rating)),
        four-star-count: (if (is-eq new-rating u4) (+ (get four-star-count current-rating) u1) (get four-star-count current-rating)),
        three-star-count: (if (is-eq new-rating u3) (+ (get three-star-count current-rating) u1) (get three-star-count current-rating)),
        two-star-count: (if (is-eq new-rating u2) (+ (get two-star-count current-rating) u1) (get two-star-count current-rating)),
        one-star-count: (if (is-eq new-rating u1) (+ (get one-star-count current-rating) u1) (get one-star-count current-rating)),
        last-rating-date: block-height,
        flagged: (get flagged current-rating)
      }
    )
  )
)

;; Update safety score
(define-private (update-safety-score (driver principal) (points-change int) (reason (string-ascii 50)))
  (let ((current-score (default-to
                         { base-score: u1000, current-score: u1000, rating-points: u0, training-points: u0,
                           incident-deductions: u0, bonus-points: u0, last-updated: u0,
                           score-history: (list), alerts: (list) }
                         (map-get? driver-safety-scores { driver: driver }))))
    
    (let ((new-score (if (< points-change 0)
                      (if (>= (get current-score current-score) (to-uint (- 0 points-change)))
                        (- (get current-score current-score) (to-uint (- 0 points-change)))
                        u0)
                      (+ (get current-score current-score) (to-uint points-change)))))
      
      (map-set driver-safety-scores
        { driver: driver }
        (merge current-score {
          current-score: new-score,
          last-updated: block-height
        })
      )
    )
  )
)

;; Check if verification is expired
(define-private (is-verification-expired (expiry-date uint))
  (> block-height expiry-date)
)

;; Validate rating input
(define-private (valid-rating (rating uint))
  (and (>= rating u1) (<= rating u5))
)

;; Public Functions

;; Submit driver license for verification
(define-public (submit-driver-license
  (license-number (string-ascii 50))
  (license-class (string-ascii 10))
  (issue-state (string-ascii 20))
  (expiry-date uint)
  (restrictions (list 5 (string-ascii 50))))
  
  (begin
    (asserts! (> expiry-date block-height) err-invalid-input)
    
    (map-set driver-licenses
      { driver: tx-sender }
      {
        license-number: license-number,
        license-class: license-class,
        issue-state: issue-state,
        expiry-date: expiry-date,
        verified-at: u0,
        verification-status: verification-pending,
        verifier: none,
        restrictions: restrictions,
        points: u0,
        suspended: false
      }
    )
    (ok (get-next-verification-id))
  )
)

;; Submit insurance policy for verification
(define-public (submit-insurance-policy
  (policy-number (string-ascii 50))
  (provider (string-ascii 100))
  (coverage-amount uint)
  (liability-coverage uint)
  (comprehensive bool)
  (collision bool)
  (expiry-date uint))
  
  (begin
    (asserts! (> expiry-date block-height) err-invalid-input)
    (asserts! (> coverage-amount u0) err-invalid-input)
    
    (map-set insurance-policies
      { driver: tx-sender }
      {
        policy-number: policy-number,
        provider: provider,
        coverage-amount: coverage-amount,
        liability-coverage: liability-coverage,
        comprehensive: comprehensive,
        collision: collision,
        issue-date: block-height,
        expiry-date: expiry-date,
        verified-at: u0,
        verification-status: verification-pending,
        verifier: none
      }
    )
    (ok (get-next-verification-id))
  )
)

;; Submit vehicle inspection results
(define-public (submit-vehicle-inspection
  (vehicle-id (string-ascii 50))
  (vin (string-ascii 17))
  (make (string-ascii 50))
  (model (string-ascii 50))
  (year uint)
  (license-plate (string-ascii 20))
  (inspector-name (string-ascii 100))
  (inspector-license (string-ascii 50))
  (safety-rating uint)
  (defects-found (list 10 (string-ascii 100)))
  (repairs-required (list 10 (string-ascii 100)))
  (passed bool))
  
  (begin
    (asserts! (>= safety-rating u1) err-invalid-input)
    (asserts! (<= safety-rating u100) err-invalid-input)
    (asserts! (> year u1980) err-invalid-input)
    
    (map-set vehicle-inspections
      { driver: tx-sender, vehicle-id: vehicle-id }
      {
        vin: vin,
        make: make,
        model: model,
        year: year,
        license-plate: license-plate,
        inspection-date: block-height,
        expiry-date: (+ block-height (var-get vehicle-inspection-period)),
        inspector-name: inspector-name,
        inspector-license: inspector-license,
        safety-rating: safety-rating,
        defects-found: defects-found,
        repairs-required: repairs-required,
        passed: passed,
        verification-status: (if passed verification-approved verification-rejected)
      }
    )
    (ok (get-next-verification-id))
  )
)

;; Submit background check results (admin only)
(define-public (submit-background-check
  (driver principal)
  (check-provider (string-ascii 100))
  (criminal-record bool)
  (driving-violations uint)
  (dui-convictions uint)
  (license-suspensions uint)
  (accident-history uint)
  (risk-score uint)
  (notes (optional (string-ascii 500))))
  
  (let ((cleared (and (not criminal-record)
                      (< driving-violations u5)
                      (is-eq dui-convictions u0)
                      (is-eq license-suspensions u0)
                      (< accident-history u3)
                      (< risk-score u300))))
    
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set background-checks
      { driver: driver }
      {
        check-date: block-height,
        check-provider: check-provider,
        criminal-record: criminal-record,
        driving-violations: driving-violations,
        dui-convictions: dui-convictions,
        license-suspensions: license-suspensions,
        accident-history: accident-history,
        risk-score: risk-score,
        cleared: cleared,
        verification-status: (if cleared verification-approved verification-rejected),
        verifier: (some tx-sender),
        notes: notes
      }
    )
    
    ;; Update safety score based on background check
    (update-safety-score driver (if cleared 100 -200) "background-check")
    
    (ok cleared)
  )
)

;; Rate user after trip completion
(define-public (rate-user
  (rated-user principal)
  (trip-id uint)
  (overall-rating uint)
  (safety-rating uint)
  (punctuality uint)
  (communication uint)
  (vehicle-condition (optional uint))
  (comments (optional (string-ascii 300)))
  (anonymous bool))
  
  (begin
    (asserts! (valid-rating overall-rating) err-invalid-input)
    (asserts! (valid-rating safety-rating) err-invalid-input)
    (asserts! (valid-rating punctuality) err-invalid-input)
    (asserts! (valid-rating communication) err-invalid-input)
    (asserts! (not (is-eq tx-sender rated-user)) err-invalid-input)
    
    ;; Record the rating
    (map-set rating-records
      { rater: tx-sender, rated: rated-user, trip-id: trip-id }
      {
        rating: overall-rating,
        safety-rating: safety-rating,
        punctuality: punctuality,
        communication: communication,
        vehicle-condition: vehicle-condition,
        comments: comments,
        anonymous: anonymous,
        created-at: block-height,
        verified-trip: true ;; Would check with trip-matching contract in production
      }
    )
    
    ;; Update overall rating
    (update-user-rating rated-user overall-rating)
    
    ;; Update safety score for safety rating
    (update-safety-score rated-user (+ (* (to-int safety-rating) 10) -25) "user-rating")
    
    (ok true)
  )
)

;; Report safety incident
(define-public (report-safety-incident
  (reported-user principal)
  (trip-id (optional uint))
  (incident-type (string-ascii 50))
  (severity uint)
  (description (string-ascii 500))
  (location (optional { lat: int, lng: int }))
  (witnesses (list 3 principal))
  (evidence-hash (optional (buff 32))))
  
  (let ((incident-id (get-next-incident-id)))
    (asserts! (>= severity u1) err-invalid-input)
    (asserts! (<= severity u5) err-invalid-input)
    (asserts! (not (is-eq tx-sender reported-user)) err-invalid-input)
    
    (map-set safety-incidents
      { incident-id: incident-id }
      {
        reporter: tx-sender,
        reported-user: reported-user,
        trip-id: trip-id,
        incident-type: incident-type,
        severity: severity,
        description: description,
        location: location,
        witnesses: witnesses,
        evidence-hash: evidence-hash,
        reported-at: block-height,
        investigation-status: verification-pending,
        resolved: false,
        resolution: none,
        actions-taken: (list)
      }
    )
    
    ;; Deduct safety score points based on severity
    (update-safety-score reported-user (* (to-int severity) -50) "safety-incident")
    
    (ok incident-id)
  )
)

;; Add emergency contacts
(define-public (add-emergency-contacts
  (primary-name (string-ascii 100))
  (primary-phone (string-ascii 20))
  (primary-relationship (string-ascii 30))
  (secondary-contact (optional { name: (string-ascii 100), phone: (string-ascii 20), relationship: (string-ascii 30) }))
  (medical-info (optional (string-ascii 200)))
  (special-instructions (optional (string-ascii 300))))
  
  (begin
    (map-set emergency-contacts
      { user: tx-sender }
      {
        primary-contact: { name: primary-name, phone: primary-phone, relationship: primary-relationship },
        secondary-contact: secondary-contact,
        medical-info: medical-info,
        special-instructions: special-instructions,
        consent-to-contact: true,
        last-updated: block-height
      }
    )
    (ok true)
  )
)

;; Add safety certification
(define-public (add-safety-certification
  (certification-type (string-ascii 50))
  (certification-name (string-ascii 100))
  (issuing-organization (string-ascii 100))
  (expiry-date uint)
  (certificate-number (string-ascii 50)))
  
  (begin
    (asserts! (> expiry-date block-height) err-invalid-input)
    
    (map-set safety-certifications
      { driver: tx-sender, certification-type: certification-type }
      {
        certification-name: certification-name,
        issuing-organization: issuing-organization,
        issue-date: block-height,
        expiry-date: expiry-date,
        certificate-number: certificate-number,
        verified: false,
        verification-date: none,
        points-awarded: u0
      }
    )
    
    (ok true)
  )
)

;; Admin Functions

;; Verify driver license (admin only)
(define-public (verify-driver-license (driver principal) (approved bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? driver-licenses { driver: driver })
      license-info (map-set driver-licenses
                     { driver: driver }
                     (merge license-info {
                       verified-at: block-height,
                       verification-status: (if approved verification-approved verification-rejected),
                       verifier: (some tx-sender)
                     }))
      false
    )
    
    ;; Update safety score
    (update-safety-score driver (if approved 100 -100) "license-verification")
    
    (ok true)
  )
)

;; Verify insurance policy (admin only)  
(define-public (verify-insurance-policy (driver principal) (approved bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? insurance-policies { driver: driver })
      policy-info (map-set insurance-policies
                    { driver: driver }
                    (merge policy-info {
                      verified-at: block-height,
                      verification-status: (if approved verification-approved verification-rejected),
                      verifier: (some tx-sender)
                    }))
      false
    )
    
    ;; Update safety score
    (update-safety-score driver (if approved 100 -100) "insurance-verification")
    
    (ok true)
  )
)

;; Verify safety certification (admin only)
(define-public (verify-safety-certification 
  (driver principal) 
  (certification-type (string-ascii 50)) 
  (approved bool) 
  (points-awarded uint))
  
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? safety-certifications { driver: driver, certification-type: certification-type })
      cert-info (map-set safety-certifications
                  { driver: driver, certification-type: certification-type }
                  (merge cert-info {
                    verified: approved,
                    verification-date: (some block-height),
                    points-awarded: (if approved points-awarded u0)
                  }))
      false
    )
    
    ;; Update safety score with certification points
    (update-safety-score driver (to-int (if approved points-awarded u0)) "certification")
    
    (ok true)
  )
)

;; Resolve safety incident (admin only)
(define-public (resolve-safety-incident
  (incident-id uint)
  (resolution (string-ascii 300))
  (actions-taken (list 5 (string-ascii 100))))
  
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? safety-incidents { incident-id: incident-id })
      incident-info (map-set safety-incidents
                      { incident-id: incident-id }
                      (merge incident-info {
                        investigation-status: verification-approved,
                        resolved: true,
                        resolution: (some resolution),
                        actions-taken: actions-taken
                      }))
      false
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get driver license status
(define-read-only (get-driver-license (driver principal))
  (map-get? driver-licenses { driver: driver })
)

;; Get insurance policy status
(define-read-only (get-insurance-policy (driver principal))
  (map-get? insurance-policies { driver: driver })
)

;; Get vehicle inspection
(define-read-only (get-vehicle-inspection (driver principal) (vehicle-id (string-ascii 50)))
  (map-get? vehicle-inspections { driver: driver, vehicle-id: vehicle-id })
)

;; Get background check results
(define-read-only (get-background-check (driver principal))
  (map-get? background-checks { driver: driver })
)

;; Get user rating summary
(define-read-only (get-user-rating (user principal))
  (map-get? user-ratings { user: user })
)

;; Get specific rating record
(define-read-only (get-rating-record (rater principal) (rated principal) (trip-id uint))
  (map-get? rating-records { rater: rater, rated: rated, trip-id: trip-id })
)

;; Get safety incident details
(define-read-only (get-safety-incident (incident-id uint))
  (map-get? safety-incidents { incident-id: incident-id })
)

;; Get emergency contacts
(define-read-only (get-emergency-contacts (user principal))
  (map-get? emergency-contacts { user: user })
)

;; Get safety certification
(define-read-only (get-safety-certification (driver principal) (certification-type (string-ascii 50)))
  (map-get? safety-certifications { driver: driver, certification-type: certification-type })
)

;; Get driver safety score
(define-read-only (get-driver-safety-score (driver principal))
  (map-get? driver-safety-scores { driver: driver })
)

;; Check if driver meets minimum safety requirements
(define-read-only (driver-meets-safety-requirements (driver principal))
  (let ((license (map-get? driver-licenses { driver: driver }))
        (insurance (map-get? insurance-policies { driver: driver }))
        (background (map-get? background-checks { driver: driver }))
        (rating (map-get? user-ratings { user: driver }))
        (safety-score (map-get? driver-safety-scores { driver: driver })))
    
    (and
      ;; Valid license
      (match license
        license-data (and (is-eq (get verification-status license-data) verification-approved)
                         (not (is-verification-expired (get expiry-date license-data)))
                         (not (get suspended license-data)))
        false)
      ;; Valid insurance
      (match insurance
        insurance-data (and (is-eq (get verification-status insurance-data) verification-approved)
                           (not (is-verification-expired (get expiry-date insurance-data))))
        false)
      ;; Clear background check
      (match background
        bg-data (and (get cleared bg-data)
                    (is-eq (get verification-status bg-data) verification-approved))
        false)
      ;; Minimum rating
      (match rating
        rating-data (>= (get average-rating rating-data) (var-get min-driver-rating))
        true) ;; New drivers get the benefit of the doubt
      ;; Minimum safety score
      (match safety-score
        score-data (>= (get current-score score-data) (var-get safety-score-threshold))
        true) ;; New drivers start with full score
    )
  )
)

;; Get verification requirements status
(define-read-only (get-verification-status (driver principal))
  {
    license-verified: (match (map-get? driver-licenses { driver: driver })
                        license-data (is-eq (get verification-status license-data) verification-approved)
                        false),
    insurance-verified: (match (map-get? insurance-policies { driver: driver })
                          insurance-data (is-eq (get verification-status insurance-data) verification-approved)
                          false),
    background-cleared: (match (map-get? background-checks { driver: driver })
                          bg-data (get cleared bg-data)
                          false),
    meets-requirements: (driver-meets-safety-requirements driver)
  }
)

;; Admin functions for settings
(define-public (update-min-driver-rating (new-rating uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rating u500) err-invalid-input) ;; Max 5.0 stars
    (var-set min-driver-rating new-rating)
    (ok true)
  )
)

(define-public (update-safety-score-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-threshold u1000) err-invalid-input) ;; Max 100%
    (var-set safety-score-threshold new-threshold)
    (ok true)
  )
)

;; Get platform safety statistics
(define-read-only (get-safety-statistics)
  {
    min-rating: (var-get min-driver-rating),
    safety-threshold: (var-get safety-score-threshold),
    verification-periods: {
      license: (var-get license-verification-period),
      insurance: (var-get insurance-verification-period),
      inspection: (var-get vehicle-inspection-period)
    }
  }
)