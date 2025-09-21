;; Trip Matching Contract
;; Intelligent matching system for drivers and passengers based on routes and schedules

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-trip-full (err u105))
(define-constant err-trip-expired (err u106))
(define-constant err-already-matched (err u107))
(define-constant err-trip-not-active (err u108))

;; Data Variables
(define-data-var next-trip-id uint u1)
(define-data-var next-request-id uint u1)
(define-data-var next-match-id uint u1)
(define-data-var platform-fee-percentage uint u250) ;; 2.5%
(define-data-var max-search-radius uint u50000) ;; 50km in meters
(define-data-var min-advance-notice uint u7200) ;; 2 hours in seconds

;; Trip status constants
(define-constant trip-status-active u1)
(define-constant trip-status-full u2)
(define-constant trip-status-completed u3)
(define-constant trip-status-cancelled u4)

;; Request status constants  
(define-constant request-status-open u1)
(define-constant request-status-matched u2)
(define-constant request-status-cancelled u3)

;; Match status constants
(define-constant match-status-pending u1)
(define-constant match-status-confirmed u2)
(define-constant match-status-rejected u3)

;; Data Maps

;; Trip postings by drivers
(define-map trips
  { trip-id: uint }
  {
    driver: principal,
    origin-lat: int,
    origin-lng: int,
    destination-lat: int,
    destination-lng: int,
    departure-time: uint,
    available-seats: uint,
    total-seats: uint,
    price-per-seat: uint,
    recurring: bool,
    recurring-days: (list 7 uint), ;; Days of week (1=Monday, 7=Sunday)
    preferences: {
      smoking: bool,
      music: bool,
      conversation: (string-ascii 20),
      temperature: (string-ascii 20)
    },
    vehicle-info: {
      make: (string-ascii 50),
      model: (string-ascii 50),
      year: uint,
      color: (string-ascii 30),
      license-plate: (string-ascii 20)
    },
    status: uint,
    created-at: uint,
    notes: (optional (string-ascii 200))
  }
)

;; Ride requests by passengers
(define-map ride-requests
  { request-id: uint }
  {
    passenger: principal,
    origin-lat: int,
    origin-lng: int,
    destination-lat: int,
    destination-lng: int,
    desired-time: uint,
    time-flexibility: uint, ;; Minutes of flexibility
    max-price: uint,
    seats-needed: uint,
    preferences: {
      smoking: bool,
      music: bool,
      conversation: (string-ascii 20),
      temperature: (string-ascii 20)
    },
    status: uint,
    created-at: uint,
    notes: (optional (string-ascii 200))
  }
)

;; Trip matches
(define-map trip-matches
  { match-id: uint }
  {
    trip-id: uint,
    request-id: uint,
    driver: principal,
    passenger: principal,
    pickup-lat: int,
    pickup-lng: int,
    dropoff-lat: int,
    dropoff-lng: int,
    seats-allocated: uint,
    cost-per-seat: uint,
    status: uint,
    created-at: uint,
    confirmed-at: (optional uint),
    driver-confirmed: bool,
    passenger-confirmed: bool
  }
)

;; User profiles
(define-map user-profiles
  { user: principal }
  {
    name: (string-ascii 100),
    phone: (string-ascii 20),
    email: (string-ascii 100),
    rating: uint, ;; Rating * 100 (e.g., 475 = 4.75 stars)
    total-trips: uint,
    verification-level: uint,
    preferences: {
      default-smoking: bool,
      default-music: bool,
      default-conversation: (string-ascii 20),
      default-temperature: (string-ascii 20)
    },
    created-at: uint,
    active: bool
  }
)

;; Trip participants tracking
(define-map trip-participants
  { trip-id: uint, participant: principal }
  {
    seats-taken: uint,
    joined-at: uint,
    pickup-point: { lat: int, lng: int },
    dropoff-point: { lat: int, lng: int }
  }
)

;; Statistics tracking
(define-map user-statistics
  { user: principal }
  {
    trips-completed: uint,
    trips-cancelled: uint,
    total-distance: uint,
    total-savings: uint,
    carbon-saved: uint, ;; grams of CO2
    last-activity: uint
  }
)

;; Private Functions

;; Calculate distance between two points (simplified)
(define-private (calculate-distance (lat1 int) (lng1 int) (lat2 int) (lng2 int))
  (let ((lat-diff (if (>= lat1 lat2) (- lat1 lat2) (- lat2 lat1)))
        (lng-diff (if (>= lng1 lng2) (- lng1 lng2) (- lng2 lng1))))
    (to-uint (+ (* lat-diff lat-diff) (* lng-diff lng-diff)))
  )
)

;; Check if trip preferences match
(define-private (preferences-compatible (trip-prefs { smoking: bool, music: bool, conversation: (string-ascii 20), temperature: (string-ascii 20) })
                                       (request-prefs { smoking: bool, music: bool, conversation: (string-ascii 20), temperature: (string-ascii 20) }))
  (and 
    (is-eq (get smoking trip-prefs) (get smoking request-prefs))
    (is-eq (get music trip-prefs) (get music request-prefs))
  )
)

;; Generate unique IDs
(define-private (get-next-trip-id)
  (let ((current-id (var-get next-trip-id)))
    (var-set next-trip-id (+ current-id u1))
    current-id
  )
)

(define-private (get-next-request-id)
  (let ((current-id (var-get next-request-id)))
    (var-set next-request-id (+ current-id u1))
    current-id
  )
)

(define-private (get-next-match-id)
  (let ((current-id (var-get next-match-id)))
    (var-set next-match-id (+ current-id u1))
    current-id
  )
)

;; Validate geographic coordinates
(define-private (valid-coordinates (lat int) (lng int))
  (and 
    (>= lat -900000) (<= lat 900000)  ;; -90 to 90 degrees * 10000
    (>= lng -1800000) (<= lng 1800000) ;; -180 to 180 degrees * 10000
  )
)

;; Check if user exists
(define-private (user-exists (user principal))
  (is-some (map-get? user-profiles { user: user }))
)

;; Update user statistics
(define-private (update-user-stats (user principal) (trip-completed bool) (distance uint) (savings uint))
  (let ((current-stats (default-to 
                         { trips-completed: u0, trips-cancelled: u0, total-distance: u0, 
                           total-savings: u0, carbon-saved: u0, last-activity: block-height }
                         (map-get? user-statistics { user: user }))))
    (map-set user-statistics
      { user: user }
      {
        trips-completed: (if trip-completed (+ (get trips-completed current-stats) u1) (get trips-completed current-stats)),
        trips-cancelled: (if (not trip-completed) (+ (get trips-cancelled current-stats) u1) (get trips-cancelled current-stats)),
        total-distance: (+ (get total-distance current-stats) distance),
        total-savings: (+ (get total-savings current-stats) savings),
        carbon-saved: (+ (get carbon-saved current-stats) (* distance u200)), ;; Estimate 200g CO2 per km
        last-activity: block-height
      }
    )
  )
)

;; Public Functions

;; Create user profile
(define-public (create-user-profile 
  (name (string-ascii 100))
  (phone (string-ascii 20))
  (email (string-ascii 100))
  (default-smoking bool)
  (default-music bool)
  (default-conversation (string-ascii 20))
  (default-temperature (string-ascii 20)))
  
  (if (user-exists tx-sender)
    err-already-exists
    (begin
      (map-set user-profiles
        { user: tx-sender }
        {
          name: name,
          phone: phone,
          email: email,
          rating: u500, ;; Start with 5.0 rating
          total-trips: u0,
          verification-level: u1,
          preferences: {
            default-smoking: default-smoking,
            default-music: default-music,
            default-conversation: default-conversation,
            default-temperature: default-temperature
          },
          created-at: block-height,
          active: true
        }
      )
      (ok true)
    )
  )
)

;; Post a trip (driver)
(define-public (post-trip
  (origin-lat int) (origin-lng int)
  (destination-lat int) (destination-lng int)
  (departure-time uint)
  (available-seats uint)
  (price-per-seat uint)
  (recurring bool)
  (recurring-days (list 7 uint))
  (smoking bool) (music bool) (conversation (string-ascii 20)) (temperature (string-ascii 20))
  (make (string-ascii 50)) (model (string-ascii 50)) (year uint) (color (string-ascii 30)) (license-plate (string-ascii 20))
  (notes (optional (string-ascii 200))))
  
  (let ((trip-id (get-next-trip-id)))
    (asserts! (user-exists tx-sender) err-unauthorized)
    (asserts! (valid-coordinates origin-lat origin-lng) err-invalid-input)
    (asserts! (valid-coordinates destination-lat destination-lng) err-invalid-input)
    (asserts! (> available-seats u0) err-invalid-input)
    (asserts! (> departure-time (+ block-height (var-get min-advance-notice))) err-invalid-input)
    
    (map-set trips
      { trip-id: trip-id }
      {
        driver: tx-sender,
        origin-lat: origin-lat,
        origin-lng: origin-lng,
        destination-lat: destination-lat,
        destination-lng: destination-lng,
        departure-time: departure-time,
        available-seats: available-seats,
        total-seats: available-seats,
        price-per-seat: price-per-seat,
        recurring: recurring,
        recurring-days: recurring-days,
        preferences: {
          smoking: smoking,
          music: music,
          conversation: conversation,
          temperature: temperature
        },
        vehicle-info: {
          make: make,
          model: model,
          year: year,
          color: color,
          license-plate: license-plate
        },
        status: trip-status-active,
        created-at: block-height,
        notes: notes
      }
    )
    (ok trip-id)
  )
)

;; Request a ride (passenger)
(define-public (request-ride
  (origin-lat int) (origin-lng int)
  (destination-lat int) (destination-lng int)
  (desired-time uint)
  (time-flexibility uint)
  (max-price uint)
  (seats-needed uint)
  (smoking bool) (music bool) (conversation (string-ascii 20)) (temperature (string-ascii 20))
  (notes (optional (string-ascii 200))))
  
  (let ((request-id (get-next-request-id)))
    (asserts! (user-exists tx-sender) err-unauthorized)
    (asserts! (valid-coordinates origin-lat origin-lng) err-invalid-input)
    (asserts! (valid-coordinates destination-lat destination-lng) err-invalid-input)
    (asserts! (> seats-needed u0) err-invalid-input)
    
    (map-set ride-requests
      { request-id: request-id }
      {
        passenger: tx-sender,
        origin-lat: origin-lat,
        origin-lng: origin-lng,
        destination-lat: destination-lat,
        destination-lng: destination-lng,
        desired-time: desired-time,
        time-flexibility: time-flexibility,
        max-price: max-price,
        seats-needed: seats-needed,
        preferences: {
          smoking: smoking,
          music: music,
          conversation: conversation,
          temperature: temperature
        },
        status: request-status-open,
        created-at: block-height,
        notes: notes
      }
    )
    (ok request-id)
  )
)

;; Create a match between trip and request
(define-public (create-match 
  (trip-id uint) 
  (request-id uint)
  (pickup-lat int) (pickup-lng int)
  (dropoff-lat int) (dropoff-lng int)
  (seats-allocated uint))
  
  (let ((trip (unwrap! (map-get? trips { trip-id: trip-id }) err-not-found))
        (request (unwrap! (map-get? ride-requests { request-id: request-id }) err-not-found))
        (match-id (get-next-match-id)))
    
    (asserts! (is-eq (get status trip) trip-status-active) err-trip-not-active)
    (asserts! (is-eq (get status request) request-status-open) err-already-matched)
    (asserts! (>= (get available-seats trip) seats-allocated) err-trip-full)
    (asserts! (>= (get max-price request) (get price-per-seat trip)) err-invalid-input)
    (asserts! (preferences-compatible (get preferences trip) (get preferences request)) err-invalid-input)
    
    (map-set trip-matches
      { match-id: match-id }
      {
        trip-id: trip-id,
        request-id: request-id,
        driver: (get driver trip),
        passenger: (get passenger request),
        pickup-lat: pickup-lat,
        pickup-lng: pickup-lng,
        dropoff-lat: dropoff-lat,
        dropoff-lng: dropoff-lng,
        seats-allocated: seats-allocated,
        cost-per-seat: (get price-per-seat trip),
        status: match-status-pending,
        created-at: block-height,
        confirmed-at: none,
        driver-confirmed: false,
        passenger-confirmed: false
      }
    )
    
    (ok match-id)
  )
)

;; Confirm match (both driver and passenger need to confirm)
(define-public (confirm-match (match-id uint))
  (let ((match-info (unwrap! (map-get? trip-matches { match-id: match-id }) err-not-found)))
    (asserts! (is-eq (get status match-info) match-status-pending) err-already-matched)
    (asserts! (or (is-eq tx-sender (get driver match-info)) (is-eq tx-sender (get passenger match-info))) err-unauthorized)
    
    (let ((driver-confirms (if (is-eq tx-sender (get driver match-info)) true (get driver-confirmed match-info)))
          (passenger-confirms (if (is-eq tx-sender (get passenger match-info)) true (get passenger-confirmed match-info))))
      
      (map-set trip-matches
        { match-id: match-id }
        (merge match-info {
          driver-confirmed: driver-confirms,
          passenger-confirmed: passenger-confirms,
          status: (if (and driver-confirms passenger-confirms) match-status-confirmed match-status-pending),
          confirmed-at: (if (and driver-confirms passenger-confirms) (some block-height) none)
        })
      )
      
      ;; Update trip and request status if both confirmed
      (if (and driver-confirms passenger-confirms)
        (begin
          ;; Update trip available seats
          (let ((trip (unwrap! (map-get? trips { trip-id: (get trip-id match-info) }) err-not-found)))
            (map-set trips
              { trip-id: (get trip-id match-info) }
              (merge trip {
                available-seats: (- (get available-seats trip) (get seats-allocated match-info))
              })
            )
          )
          ;; Update request status  
          (let ((request (unwrap! (map-get? ride-requests { request-id: (get request-id match-info) }) err-not-found)))
            (map-set ride-requests
              { request-id: (get request-id match-info) }
              (merge request {
                status: request-status-matched
              })
            )
          )
          ;; Add participant to trip
          (map-set trip-participants
            { trip-id: (get trip-id match-info), participant: (get passenger match-info) }
            {
              seats-taken: (get seats-allocated match-info),
              joined-at: block-height,
              pickup-point: { lat: (get pickup-lat match-info), lng: (get pickup-lng match-info) },
              dropoff-point: { lat: (get dropoff-lat match-info), lng: (get dropoff-lng match-info) }
            }
          )
        )
        true
      )
      
      (ok true)
    )
  )
)

;; Update trip status
(define-public (update-trip-status (trip-id uint) (new-status uint))
  (let ((trip (unwrap! (map-get? trips { trip-id: trip-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get driver trip)) err-unauthorized)
    
    (map-set trips
      { trip-id: trip-id }
      (merge trip { status: new-status })
    )
    (ok true)
  )
)

;; Cancel trip
(define-public (cancel-trip (trip-id uint))
  (let ((trip (unwrap! (map-get? trips { trip-id: trip-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get driver trip)) err-unauthorized)
    (asserts! (not (is-eq (get status trip) trip-status-completed)) err-trip-not-active)
    
    (map-set trips
      { trip-id: trip-id }
      (merge trip { status: trip-status-cancelled })
    )
    
    ;; Update statistics
    (update-user-stats tx-sender false u0 u0)
    
    (ok true)
  )
)

;; Cancel ride request
(define-public (cancel-request (request-id uint))
  (let ((request (unwrap! (map-get? ride-requests { request-id: request-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get passenger request)) err-unauthorized)
    
    (map-set ride-requests
      { request-id: request-id }
      (merge request { status: request-status-cancelled })
    )
    (ok true)
  )
)

;; Complete trip (mark as completed)
(define-public (complete-trip (trip-id uint) (distance-traveled uint))
  (let ((trip (unwrap! (map-get? trips { trip-id: trip-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get driver trip)) err-unauthorized)
    (asserts! (is-eq (get status trip) trip-status-active) err-trip-not-active)
    
    (map-set trips
      { trip-id: trip-id }
      (merge trip { status: trip-status-completed })
    )
    
    ;; Update driver statistics
    (update-user-stats tx-sender true distance-traveled (* (get price-per-seat trip) (- (get total-seats trip) (get available-seats trip))))
    
    (ok true)
  )
)

;; Read-only functions

;; Get trip details
(define-read-only (get-trip (trip-id uint))
  (map-get? trips { trip-id: trip-id })
)

;; Get ride request details
(define-read-only (get-request (request-id uint))
  (map-get? ride-requests { request-id: request-id })
)

;; Get match details
(define-read-only (get-match (match-id uint))
  (map-get? trip-matches { match-id: match-id })
)

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles { user: user })
)

;; Get user statistics
(define-read-only (get-user-statistics (user principal))
  (map-get? user-statistics { user: user })
)

;; Get trip participants
(define-read-only (get-trip-participant (trip-id uint) (participant principal))
  (map-get? trip-participants { trip-id: trip-id, participant: participant })
)

;; Check if trip has available seats
(define-read-only (trip-has-seats (trip-id uint))
  (match (map-get? trips { trip-id: trip-id })
    trip-data (> (get available-seats trip-data) u0)
    false
  )
)

;; Calculate compatibility score (simplified)
(define-read-only (calculate-compatibility (trip-id uint) (request-id uint))
  (match (map-get? trips { trip-id: trip-id })
    trip-data (match (map-get? ride-requests { request-id: request-id })
      request-data (let ((distance-score (if (> (calculate-distance 
                                                    (get origin-lat trip-data) (get origin-lng trip-data)
                                                    (get origin-lat request-data) (get origin-lng request-data)) u1000)
                                               u0
                                               (- u1000 (calculate-distance 
                                                    (get origin-lat trip-data) (get origin-lng trip-data)
                                                    (get origin-lat request-data) (get origin-lng request-data)))))
                         (price-score (if (<= (get price-per-seat trip-data) (get max-price request-data)) u500 u0))
                         (pref-score (if (preferences-compatible (get preferences trip-data) (get preferences request-data)) u300 u0)))
                     (+ distance-score price-score pref-score))
      u0)
    u0
  )
)

;; Admin functions

;; Update platform settings (contract owner only)
(define-public (update-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-input) ;; Max 10%
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

(define-public (update-search-radius (new-radius uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set max-search-radius new-radius)
    (ok true)
  )
)

(define-public (update-advance-notice (new-notice uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set min-advance-notice new-notice)
    (ok true)
  )
)

;; Get platform settings
(define-read-only (get-platform-settings)
  {
    fee-percentage: (var-get platform-fee-percentage),
    max-radius: (var-get max-search-radius),
    min-notice: (var-get min-advance-notice),
    next-trip-id: (var-get next-trip-id),
    next-request-id: (var-get next-request-id),
    next-match-id: (var-get next-match-id)
  }
)