;; Cost Sharing Contract
;; Transparent and fair cost calculation for shared transportation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-insufficient-funds (err u204))
(define-constant err-payment-failed (err u205))
(define-constant err-already-paid (err u206))
(define-constant err-trip-not-completed (err u207))

;; Data Variables
(define-data-var platform-fee-rate uint u250) ;; 2.5%
(define-data-var base-rate-per-km uint u15) ;; 0.15 STX per km
(define-data-var fuel-price-multiplier uint u100) ;; 100% base fuel cost
(define-data-var maintenance-rate-per-km uint u5) ;; 0.05 STX per km for maintenance
(define-data-var insurance-rate-per-trip uint u50) ;; 0.50 STX per trip for insurance
(define-data-var next-payment-id uint u1)
(define-data-var total-platform-fees uint u0)

;; Payment status constants
(define-constant payment-status-pending u1)
(define-constant payment-status-completed u2)
(define-constant payment-status-failed u3)
(define-constant payment-status-refunded u4)

;; Trip cost calculation data
(define-map trip-costs
  { trip-id: uint }
  {
    base-cost: uint,
    fuel-cost: uint,
    maintenance-cost: uint,
    insurance-cost: uint,
    platform-fee: uint,
    total-cost: uint,
    cost-per-seat: uint,
    distance-km: uint,
    fuel-efficiency: uint, ;; km per liter
    current-fuel-price: uint, ;; STX per liter
    calculated-at: uint,
    driver: principal
  }
)

;; Payment tracking
(define-map payments
  { payment-id: uint }
  {
    trip-id: uint,
    payer: principal,
    recipient: principal,
    amount: uint,
    payment-type: (string-ascii 20), ;; "trip-cost", "incentive", "refund"
    status: uint,
    created-at: uint,
    processed-at: (optional uint),
    transaction-hash: (optional (buff 32))
  }
)

;; Trip participants and their costs
(define-map trip-participant-costs
  { trip-id: uint, participant: principal }
  {
    seats-used: uint,
    cost-share: uint,
    distance-share: uint, ;; percentage of total distance
    pickup-cost: uint,
    dropoff-cost: uint,
    payment-status: uint,
    paid-at: (optional uint)
  }
)

;; Driver expense tracking
(define-map driver-expenses
  { driver: principal, expense-id: uint }
  {
    trip-id: (optional uint),
    expense-type: (string-ascii 30), ;; "fuel", "maintenance", "insurance", "registration"
    amount: uint,
    date: uint,
    odometer-reading: (optional uint),
    receipt-hash: (optional (buff 32)),
    verified: bool
  }
)

;; Vehicle information for cost calculations
(define-map vehicle-profiles
  { driver: principal }
  {
    make: (string-ascii 50),
    model: (string-ascii 50),
    year: uint,
    fuel-type: (string-ascii 20), ;; "gasoline", "diesel", "hybrid", "electric"
    fuel-efficiency: uint, ;; km per liter (or equivalent for electric)
    maintenance-cost-per-km: uint,
    insurance-cost-monthly: uint,
    depreciation-per-km: uint,
    last-updated: uint
  }
)

;; Incentive tracking
(define-map user-incentives
  { user: principal }
  {
    total-earned: uint,
    trips-completed: uint,
    fuel-savings-generated: uint,
    carbon-offset-kg: uint,
    last-incentive: uint,
    loyalty-level: uint, ;; 1-5 stars
    bonus-multiplier: uint ;; percentage bonus (100 = no bonus, 110 = 10% bonus)
  }
)

;; Fuel price tracking
(define-map fuel-prices
  { date: uint }
  {
    gasoline-price: uint, ;; STX per liter
    diesel-price: uint,
    electricity-price: uint, ;; STX per kWh
    updated-by: principal,
    verified: bool
  }
)

;; Private Functions

;; Generate unique payment ID
(define-private (get-next-payment-id)
  (let ((current-id (var-get next-payment-id)))
    (var-set next-payment-id (+ current-id u1))
    current-id
  )
)

;; Calculate base trip cost
(define-private (calculate-base-cost (distance-km uint) (fuel-efficiency uint) (fuel-price uint))
  (let ((fuel-needed (/ (* distance-km u1000) fuel-efficiency)) ;; liters * 1000 for precision
        (fuel-cost (/ (* fuel-needed fuel-price) u1000)))
    (+ fuel-cost (* distance-km (var-get maintenance-rate-per-km)))
  )
)

;; Calculate platform fee
(define-private (calculate-platform-fee (base-amount uint))
  (/ (* base-amount (var-get platform-fee-rate)) u10000)
)

;; Get current fuel price for vehicle type
(define-private (get-current-fuel-price (fuel-type (string-ascii 20)))
  (let ((today-price (map-get? fuel-prices { date: block-height })))
    (match today-price
      price-data (if (is-eq fuel-type "gasoline")
                    (get gasoline-price price-data)
                    (if (is-eq fuel-type "diesel")
                      (get diesel-price price-data)
                      (get electricity-price price-data)))
      u50000 ;; Default price if not set (0.50 STX per liter)
    )
  )
)

;; Calculate incentive bonus
(define-private (calculate-incentive (user principal) (base-amount uint))
  (match (map-get? user-incentives { user: user })
    incentive-data (let ((multiplier (get bonus-multiplier incentive-data)))
                     (/ (* base-amount (- multiplier u100)) u100))
    u0 ;; No bonus if no incentive data
  )
)

;; Update user incentive stats
(define-private (update-user-incentives (user principal) (trip-completed bool) (savings uint) (carbon-kg uint))
  (let ((current-incentives (default-to
                              { total-earned: u0, trips-completed: u0, fuel-savings-generated: u0,
                                carbon-offset-kg: u0, last-incentive: u0, loyalty-level: u1, bonus-multiplier: u100 }
                              (map-get? user-incentives { user: user }))))
    (map-set user-incentives
      { user: user }
      {
        total-earned: (get total-earned current-incentives),
        trips-completed: (if trip-completed (+ (get trips-completed current-incentives) u1) (get trips-completed current-incentives)),
        fuel-savings-generated: (+ (get fuel-savings-generated current-incentives) savings),
        carbon-offset-kg: (+ (get carbon-offset-kg current-incentives) carbon-kg),
        last-incentive: block-height,
        loyalty-level: (if (< (+ u1 (/ (get trips-completed current-incentives) u10)) u5) (+ u1 (/ (get trips-completed current-incentives) u10)) u5), ;; Level up every 10 trips
        bonus-multiplier: (+ u100 (* u2 (if (< (+ u1 (/ (get trips-completed current-incentives) u10)) u5) (+ u1 (/ (get trips-completed current-incentives) u10)) u5))) ;; 2% bonus per loyalty level
      }
    )
  )
)

;; Public Functions

;; Register vehicle for cost calculations
(define-public (register-vehicle 
  (make (string-ascii 50))
  (model (string-ascii 50))
  (year uint)
  (fuel-type (string-ascii 20))
  (fuel-efficiency uint)
  (maintenance-cost-per-km uint)
  (insurance-cost-monthly uint)
  (depreciation-per-km uint))
  
  (begin
    (asserts! (> fuel-efficiency u0) err-invalid-input)
    (asserts! (> year u1950) err-invalid-input)
    
    (map-set vehicle-profiles
      { driver: tx-sender }
      {
        make: make,
        model: model,
        year: year,
        fuel-type: fuel-type,
        fuel-efficiency: fuel-efficiency,
        maintenance-cost-per-km: maintenance-cost-per-km,
        insurance-cost-monthly: insurance-cost-monthly,
        depreciation-per-km: depreciation-per-km,
        last-updated: block-height
      }
    )
    (ok true)
  )
)

;; Calculate trip cost
(define-public (calculate-trip-cost 
  (trip-id uint)
  (distance-km uint)
  (driver principal)
  (passenger-count uint))
  
  (let ((vehicle (unwrap! (map-get? vehicle-profiles { driver: driver }) err-not-found))
        (fuel-price (get-current-fuel-price (get fuel-type vehicle)))
        (base-cost (calculate-base-cost distance-km (get fuel-efficiency vehicle) fuel-price))
        (maintenance-cost (* distance-km (get maintenance-cost-per-km vehicle)))
        (insurance-cost (var-get insurance-rate-per-trip))
        (depreciation-cost (* distance-km (get depreciation-per-km vehicle)))
        (subtotal (+ base-cost maintenance-cost insurance-cost depreciation-cost))
        (platform-fee (calculate-platform-fee subtotal))
        (total-cost (+ subtotal platform-fee))
        (cost-per-seat (/ total-cost (+ passenger-count u1)))) ;; +1 for driver
    
    (map-set trip-costs
      { trip-id: trip-id }
      {
        base-cost: base-cost,
        fuel-cost: (/ (* distance-km fuel-price) (get fuel-efficiency vehicle)),
        maintenance-cost: maintenance-cost,
        insurance-cost: insurance-cost,
        platform-fee: platform-fee,
        total-cost: total-cost,
        cost-per-seat: cost-per-seat,
        distance-km: distance-km,
        fuel-efficiency: (get fuel-efficiency vehicle),
        current-fuel-price: fuel-price,
        calculated-at: block-height,
        driver: driver
      }
    )
    
    (ok { total-cost: total-cost, cost-per-seat: cost-per-seat, platform-fee: platform-fee })
  )
)

;; Split costs among trip participants
(define-public (split-trip-cost 
  (trip-id uint)
  (participants (list 10 { participant: principal, seats: uint, distance-share: uint })))
  
  (let ((trip-cost (unwrap! (map-get? trip-costs { trip-id: trip-id }) err-not-found)))
    (begin
      ;; Set participant costs
      (map set-participant-cost participants)
      (ok true)
    )
  )
)

;; Helper function for splitting costs
(define-private (set-participant-cost (participant-data { participant: principal, seats: uint, distance-share: uint }))
  (let ((trip-cost (unwrap-panic (map-get? trip-costs { trip-id: u1 }))) ;; This would need to be passed properly
        (cost-share (/ (* (get total-cost trip-cost) (get distance-share participant-data)) u100))
        (pickup-cost u0) ;; Would be calculated based on route deviation
        (dropoff-cost u0)) ;; Would be calculated based on route deviation
    
    (map-set trip-participant-costs
      { trip-id: u1, participant: (get participant participant-data) } ;; trip-id needs to be passed
      {
        seats-used: (get seats participant-data),
        cost-share: cost-share,
        distance-share: (get distance-share participant-data),
        pickup-cost: pickup-cost,
        dropoff-cost: dropoff-cost,
        payment-status: payment-status-pending,
        paid-at: none
      }
    )
    true
  )
)

;; Process payment from passenger to driver
(define-public (process-payment 
  (trip-id uint)
  (recipient principal)
  (amount uint))
  
  (let ((payment-id (get-next-payment-id)))
    (asserts! (> amount u0) err-invalid-input)
    
    ;; Transfer STX from sender to recipient
    (try! (stx-transfer? amount tx-sender recipient))
    
    ;; Record payment
    (map-set payments
      { payment-id: payment-id }
      {
        trip-id: trip-id,
        payer: tx-sender,
        recipient: recipient,
        amount: amount,
        payment-type: "trip-cost",
        status: payment-status-completed,
        created-at: block-height,
        processed-at: (some block-height),
        transaction-hash: none ;; Would be set with actual transaction hash
      }
    )
    
    ;; Update participant payment status
    (match (map-get? trip-participant-costs { trip-id: trip-id, participant: tx-sender })
      participant-cost (map-set trip-participant-costs
                         { trip-id: trip-id, participant: tx-sender }
                         (merge participant-cost {
                           payment-status: payment-status-completed,
                           paid-at: (some block-height)
                         }))
      false ;; Do nothing if no participant cost found
    )
    
    ;; Calculate and transfer platform fee
    (let ((trip-cost (unwrap! (map-get? trip-costs { trip-id: trip-id }) err-not-found)))
      (try! (stx-transfer? (get platform-fee trip-cost) recipient contract-owner))
      (var-set total-platform-fees (+ (var-get total-platform-fees) (get platform-fee trip-cost)))
    )
    
    (ok payment-id)
  )
)

;; Record driver expenses
(define-public (record-expense
  (expense-id uint)
  (trip-id (optional uint))
  (expense-type (string-ascii 30))
  (amount uint)
  (odometer-reading (optional uint))
  (receipt-hash (optional (buff 32))))
  
  (begin
    (asserts! (> amount u0) err-invalid-input)
    
    (map-set driver-expenses
      { driver: tx-sender, expense-id: expense-id }
      {
        trip-id: trip-id,
        expense-type: expense-type,
        amount: amount,
        date: block-height,
        odometer-reading: odometer-reading,
        receipt-hash: receipt-hash,
        verified: false
      }
    )
    (ok true)
  )
)

;; Distribute incentives to active participants
(define-public (distribute-incentive 
  (recipient principal)
  (incentive-amount uint)
  (incentive-type (string-ascii 20)))
  
  (let ((payment-id (get-next-payment-id)))
    (asserts! (> incentive-amount u0) err-invalid-input)
    
    ;; Transfer incentive from platform fees
    (try! (stx-transfer? incentive-amount contract-owner recipient))
    
    ;; Record incentive payment
    (map-set payments
      { payment-id: payment-id }
      {
        trip-id: u0, ;; Not trip-specific
        payer: contract-owner,
        recipient: recipient,
        amount: incentive-amount,
        payment-type: incentive-type,
        status: payment-status-completed,
        created-at: block-height,
        processed-at: (some block-height),
        transaction-hash: none
      }
    )
    
    ;; Update user incentive stats
    (update-user-incentives recipient true incentive-amount (/ incentive-amount u1000)) ;; Estimate carbon offset
    
    (ok payment-id)
  )
)

;; Update fuel prices (authorized users only)
(define-public (update-fuel-prices
  (gasoline-price uint)
  (diesel-price uint)
  (electricity-price uint))
  
  (begin
    ;; For now, anyone can update. In production, this would be restricted
    (map-set fuel-prices
      { date: block-height }
      {
        gasoline-price: gasoline-price,
        diesel-price: diesel-price,
        electricity-price: electricity-price,
        updated-by: tx-sender,
        verified: false ;; Would require admin verification
      }
    )
    (ok true)
  )
)

;; Process refund
(define-public (process-refund
  (original-payment-id uint)
  (refund-amount uint)
  (reason (string-ascii 100)))
  
  (let ((original-payment (unwrap! (map-get? payments { payment-id: original-payment-id }) err-not-found))
        (refund-payment-id (get-next-payment-id)))
    
    (asserts! (is-eq tx-sender (get recipient original-payment)) err-unauthorized)
    (asserts! (>= refund-amount (get amount original-payment)) err-invalid-input)
    
    ;; Process refund transfer
    (try! (stx-transfer? refund-amount tx-sender (get payer original-payment)))
    
    ;; Record refund
    (map-set payments
      { payment-id: refund-payment-id }
      {
        trip-id: (get trip-id original-payment),
        payer: tx-sender,
        recipient: (get payer original-payment),
        amount: refund-amount,
        payment-type: "refund",
        status: payment-status-completed,
        created-at: block-height,
        processed-at: (some block-height),
        transaction-hash: none
      }
    )
    
    ;; Update original payment status
    (map-set payments
      { payment-id: original-payment-id }
      (merge original-payment { status: payment-status-refunded })
    )
    
    (ok refund-payment-id)
  )
)

;; Read-only functions

;; Get trip cost breakdown
(define-read-only (get-trip-cost (trip-id uint))
  (map-get? trip-costs { trip-id: trip-id })
)

;; Get participant cost share
(define-read-only (get-participant-cost (trip-id uint) (participant principal))
  (map-get? trip-participant-costs { trip-id: trip-id, participant: participant })
)

;; Get payment details
(define-read-only (get-payment (payment-id uint))
  (map-get? payments { payment-id: payment-id })
)

;; Get driver vehicle profile
(define-read-only (get-vehicle-profile (driver principal))
  (map-get? vehicle-profiles { driver: driver })
)

;; Get user incentive stats
(define-read-only (get-user-incentives (user principal))
  (map-get? user-incentives { user: user })
)

;; Get current fuel prices
(define-read-only (get-fuel-prices (date uint))
  (map-get? fuel-prices { date: date })
)

;; Get driver expense
(define-read-only (get-driver-expense (driver principal) (expense-id uint))
  (map-get? driver-expenses { driver: driver, expense-id: expense-id })
)

;; Calculate estimated trip cost (before actual trip)
(define-read-only (estimate-trip-cost 
  (driver principal)
  (distance-km uint)
  (passenger-count uint))
  
  (match (map-get? vehicle-profiles { driver: driver })
    vehicle (let ((fuel-price (get-current-fuel-price (get fuel-type vehicle)))
                  (base-cost (calculate-base-cost distance-km (get fuel-efficiency vehicle) fuel-price))
                  (maintenance-cost (* distance-km (get maintenance-cost-per-km vehicle)))
                  (insurance-cost (var-get insurance-rate-per-trip))
                  (depreciation-cost (* distance-km (get depreciation-per-km vehicle)))
                  (subtotal (+ base-cost maintenance-cost insurance-cost depreciation-cost))
                  (platform-fee (calculate-platform-fee subtotal))
                  (total-cost (+ subtotal platform-fee))
                  (cost-per-passenger (/ total-cost passenger-count)))
              (some { 
                total-cost: total-cost, 
                cost-per-passenger: cost-per-passenger, 
                platform-fee: platform-fee,
                fuel-cost: (/ (* distance-km fuel-price) (get fuel-efficiency vehicle)),
                maintenance-cost: maintenance-cost
              }))
    none
  )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-fees-collected: (var-get total-platform-fees),
    base-rate: (var-get base-rate-per-km),
    platform-fee-rate: (var-get platform-fee-rate),
    maintenance-rate: (var-get maintenance-rate-per-km),
    insurance-rate: (var-get insurance-rate-per-trip)
  }
)

;; Admin functions

;; Update platform rates (contract owner only)
(define-public (update-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rate u1000) err-invalid-input) ;; Max 10%
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

(define-public (update-base-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set base-rate-per-km new-rate)
    (ok true)
  )
)

(define-public (update-maintenance-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set maintenance-rate-per-km new-rate)
    (ok true)
  )
)

(define-public (update-insurance-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set insurance-rate-per-trip new-rate)
    (ok true)
  )
)

;; Verify driver expense (admin function)
(define-public (verify-expense (driver principal) (expense-id uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? driver-expenses { driver: driver, expense-id: expense-id })
      expense (map-set driver-expenses
                { driver: driver, expense-id: expense-id }
                (merge expense { verified: true }))
      false
    )
    (ok true)
  )
)

;; Emergency withdraw platform fees (contract owner only)
(define-public (withdraw-platform-fees (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (try! (stx-transfer? amount contract-owner tx-sender))
    (ok true)
  )
)