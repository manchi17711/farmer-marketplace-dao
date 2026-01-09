;; Tokenized Local Farmer Marketplace DAO
;; A decentralized marketplace where farmers collectively manage produce pricing and inventory

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-registered (err u101))
(define-constant err-already-registered (err u102))
(define-constant err-insufficient-tokens (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-produce-not-found (err u105))
(define-constant err-insufficient-stock (err u106))
(define-constant err-unauthorized (err u107))
(define-constant err-invalid-proposal (err u108))
(define-constant err-proposal-not-found (err u109))
(define-constant err-already-voted (err u110))
(define-constant err-proposal-expired (err u111))
(define-constant err-invalid-price (err u112))
(define-constant err-transfer-failed (err u113))
(define-constant err-invalid-quality (err u114))

;; Token constants
(define-constant initial-farmer-tokens u1000)
(define-constant listing-bonus-tokens u50)
(define-constant min-proposal-tokens u500)

;; Pricing constants
(define-constant min-price u100)
(define-constant max-price u1000000)

;; Data Variables
(define-data-var total-farmers uint u0)
(define-data-var total-produce-listings uint u0)
(define-data-var total-proposals uint u0)
(define-data-var marketplace-fee-percentage uint u2)
(define-data-var total-marketplace-revenue uint u0)

;; Data Maps

;; Farmer registry with governance tokens and stats
(define-map farmers
  principal
  {
    registered-at: uint,
    governance-tokens: uint,
    total-sales: uint,
    total-listings: uint,
    reputation-score: uint,
    is-active: bool
  }
)

;; Produce listings with detailed metadata
(define-map produce-listings
  uint
  {
    farmer: principal,
    produce-name: (string-ascii 50),
    description: (string-ascii 200),
    price-per-unit: uint,
    quantity-available: uint,
    unit-type: (string-ascii 20),
    quality-rating: uint,
    listed-at: uint,
    total-sold: uint,
    is-available: bool
  }
)

;; Purchase records for transparency
(define-map purchase-history
  { buyer: principal, listing-id: uint, purchase-id: uint }
  {
    quantity: uint,
    total-price: uint,
    purchased-at: uint,
    farmer: principal
  }
)

;; Governance proposals
(define-map proposals
  uint
  {
    proposer: principal,
    proposal-type: (string-ascii 30),
    target-listing-id: (optional uint),
    new-price: (optional uint),
    description: (string-ascii 300),
    votes-for: uint,
    votes-against: uint,
    created-at: uint,
    voting-ends-at: uint,
    executed: bool,
    approved: bool
  }
)

;; Track who voted on which proposals
(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { vote: bool, token-weight: uint }
)

;; Farmer reputation tracking
(define-map farmer-sales-by-produce
  { farmer: principal, produce-name: (string-ascii 50) }
  { total-quantity: uint, total-revenue: uint }
)

;; Price history for analytics
(define-map price-history
  { listing-id: uint, timestamp: uint }
  { old-price: uint, new-price: uint, changed-by: principal }
)

;; Purchase counter per buyer
(define-map buyer-purchase-count
  principal
  uint
)

;; Read-only functions

(define-read-only (get-farmer-info (farmer principal))
  (map-get? farmers farmer)
)

(define-read-only (get-produce-listing (listing-id uint))
  (map-get? produce-listings listing-id)
)

(define-read-only (get-farmer-tokens (farmer principal))
  (default-to u0 (get governance-tokens (map-get? farmers farmer)))
)

(define-read-only (get-total-farmers)
  (var-get total-farmers)
)

(define-read-only (get-total-listings)
  (var-get total-produce-listings)
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-marketplace-fee)
  (var-get marketplace-fee-percentage)
)

(define-read-only (get-marketplace-revenue)
  (var-get total-marketplace-revenue)
)

(define-read-only (is-farmer-registered (farmer principal))
  (is-some (map-get? farmers farmer))
)

(define-read-only (get-purchase-record (buyer principal) (listing-id uint) (purchase-id uint))
  (map-get? purchase-history { buyer: buyer, listing-id: listing-id, purchase-id: purchase-id })
)

(define-read-only (get-farmer-sales-stats (farmer principal) (produce-name (string-ascii 50)))
  (map-get? farmer-sales-by-produce { farmer: farmer, produce-name: produce-name })
)

(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? proposal-votes { proposal-id: proposal-id, voter: voter }))
)

(define-read-only (get-vote-record (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-buyer-purchase-count (buyer principal))
  (default-to u0 (map-get? buyer-purchase-count buyer))
)

;; Public functions

;; Register as a farmer and receive initial governance tokens
(define-public (register-farmer)
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? farmers caller)) err-already-registered)
    (map-set farmers caller {
      registered-at: stacks-block-height,
      governance-tokens: initial-farmer-tokens,
      total-sales: u0,
      total-listings: u0,
      reputation-score: u100,
      is-active: true
    })
    (var-set total-farmers (+ (var-get total-farmers) u1))
    (ok true)
  )
)

;; List produce on the marketplace
(define-public (list-produce 
  (produce-name (string-ascii 50))
  (description (string-ascii 200))
  (price-per-unit uint)
  (quantity uint)
  (unit-type (string-ascii 20))
  (quality-rating uint))
  (let
    (
      (caller tx-sender)
      (farmer-data (unwrap! (map-get? farmers caller) err-not-registered))
      (listing-id (+ (var-get total-produce-listings) u1))
    )
    (asserts! (> quantity u0) err-invalid-amount)
    (asserts! (>= price-per-unit min-price) err-invalid-price)
    (asserts! (<= price-per-unit max-price) err-invalid-price)
    (asserts! (and (>= quality-rating u1) (<= quality-rating u5)) err-invalid-quality)
    
    (map-set produce-listings listing-id {
      farmer: caller,
      produce-name: produce-name,
      description: description,
      price-per-unit: price-per-unit,
      quantity-available: quantity,
      unit-type: unit-type,
      quality-rating: quality-rating,
      listed-at: stacks-block-height,
      total-sold: u0,
      is-available: true
    })
    
    ;; Reward farmer with bonus tokens for listing
    (map-set farmers caller (merge farmer-data {
      governance-tokens: (+ (get governance-tokens farmer-data) listing-bonus-tokens),
      total-listings: (+ (get total-listings farmer-data) u1)
    }))
    
    (var-set total-produce-listings listing-id)
    (ok listing-id)
  )
)

;; Purchase produce from a listing
(define-public (purchase-produce (listing-id uint) (quantity uint))
  (let
    (
      (buyer tx-sender)
      (listing (unwrap! (map-get? produce-listings listing-id) err-produce-not-found))
      (farmer-address (get farmer listing))
      (farmer-data (unwrap! (map-get? farmers farmer-address) err-not-registered))
      (price-per-unit (get price-per-unit listing))
      (total-cost (* price-per-unit quantity))
      (marketplace-fee (/ (* total-cost (var-get marketplace-fee-percentage)) u100))
      (farmer-payment (- total-cost marketplace-fee))
      (available-quantity (get quantity-available listing))
      (purchase-id (+ (get-buyer-purchase-count buyer) u1))
    )
    (asserts! (> quantity u0) err-invalid-amount)
    (asserts! (get is-available listing) err-produce-not-found)
    (asserts! (>= available-quantity quantity) err-insufficient-stock)
    
    ;; Transfer payment to farmer
    (unwrap! (stx-transfer? farmer-payment buyer farmer-address) err-transfer-failed)
    
    ;; Transfer marketplace fee to contract
    (unwrap! (stx-transfer? marketplace-fee buyer contract-owner) err-transfer-failed)
    
    ;; Update listing quantity
    (map-set produce-listings listing-id (merge listing {
      quantity-available: (- available-quantity quantity),
      total-sold: (+ (get total-sold listing) quantity),
      is-available: (> (- available-quantity quantity) u0)
    }))
    
    ;; Update farmer stats
    (map-set farmers farmer-address (merge farmer-data {
      total-sales: (+ (get total-sales farmer-data) total-cost),
      reputation-score: (+ (get reputation-score farmer-data) u10)
    }))
    
    ;; Record purchase
    (map-set purchase-history 
      { buyer: buyer, listing-id: listing-id, purchase-id: purchase-id }
      {
        quantity: quantity,
        total-price: total-cost,
        purchased-at: stacks-block-height,
        farmer: farmer-address
      }
    )
    
    ;; Update buyer purchase count
    (map-set buyer-purchase-count buyer purchase-id)
    
    ;; Update farmer sales by produce
    (let
      (
        (produce-name (get produce-name listing))
        (current-stats (default-to 
          { total-quantity: u0, total-revenue: u0 }
          (map-get? farmer-sales-by-produce { farmer: farmer-address, produce-name: produce-name })
        ))
      )
      (map-set farmer-sales-by-produce
        { farmer: farmer-address, produce-name: produce-name }
        {
          total-quantity: (+ (get total-quantity current-stats) quantity),
          total-revenue: (+ (get total-revenue current-stats) total-cost)
        }
      )
    )
    
    ;; Update marketplace revenue
    (var-set total-marketplace-revenue (+ (var-get total-marketplace-revenue) marketplace-fee))
    
    (ok true)
  )
)

;; Create a governance proposal
(define-public (create-proposal
  (proposal-type (string-ascii 30))
  (target-listing-id (optional uint))
  (new-price (optional uint))
  (description (string-ascii 300))
  (voting-duration uint))
  (let
    (
      (proposer tx-sender)
      (farmer-data (unwrap! (map-get? farmers proposer) err-not-registered))
      (proposal-id (+ (var-get total-proposals) u1))
    )
    (asserts! (>= (get governance-tokens farmer-data) min-proposal-tokens) err-insufficient-tokens)
    (asserts! (> voting-duration u0) err-invalid-proposal)
    
    (map-set proposals proposal-id {
      proposer: proposer,
      proposal-type: proposal-type,
      target-listing-id: target-listing-id,
      new-price: new-price,
      description: description,
      votes-for: u0,
      votes-against: u0,
      created-at: stacks-block-height,
      voting-ends-at: (+ stacks-block-height voting-duration),
      executed: false,
      approved: false
    })
    
    (var-set total-proposals proposal-id)
    (ok proposal-id)
  )
)

;; Vote on a proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (voter tx-sender)
      (farmer-data (unwrap! (map-get? farmers voter) err-not-registered))
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (token-weight (get governance-tokens farmer-data))
    )
    (asserts! (not (has-voted proposal-id voter)) err-already-voted)
    (asserts! (<= stacks-block-height (get voting-ends-at proposal)) err-proposal-expired)
    (asserts! (> token-weight u0) err-insufficient-tokens)
    
    ;; Record vote
    (map-set proposal-votes
      { proposal-id: proposal-id, voter: voter }
      { vote: vote-for, token-weight: token-weight }
    )
    
    ;; Update proposal vote counts
    (if vote-for
      (map-set proposals proposal-id (merge proposal {
        votes-for: (+ (get votes-for proposal) token-weight)
      }))
      (map-set proposals proposal-id (merge proposal {
        votes-against: (+ (get votes-against proposal) token-weight)
      }))
    )
    
    (ok true)
  )
)

;; Execute an approved proposal
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (votes-for (get votes-for proposal))
      (votes-against (get votes-against proposal))
    )
    (asserts! (not (get executed proposal)) err-invalid-proposal)
    (asserts! (> stacks-block-height (get voting-ends-at proposal)) err-invalid-proposal)
    (asserts! (> votes-for votes-against) err-invalid-proposal)
    
    ;; Mark proposal as executed and approved
    (map-set proposals proposal-id (merge proposal {
      executed: true,
      approved: true
    }))
    
    ;; Execute based on proposal type
    (if (is-some (get target-listing-id proposal))
      (let
        (
          (listing-id (unwrap-panic (get target-listing-id proposal)))
          (listing (unwrap! (map-get? produce-listings listing-id) err-produce-not-found))
        )
        (if (is-some (get new-price proposal))
          (let
            (
              (price (unwrap-panic (get new-price proposal)))
            )
            (asserts! (>= price min-price) err-invalid-price)
            (asserts! (<= price max-price) err-invalid-price)
            
            ;; Record price change
            (map-set price-history
              { listing-id: listing-id, timestamp: stacks-block-height }
              {
                old-price: (get price-per-unit listing),
                new-price: price,
                changed-by: (get proposer proposal)
              }
            )
            
            ;; Update listing price
            (map-set produce-listings listing-id (merge listing {
              price-per-unit: price
            }))
            (ok true)
          )
          (ok true)
        )
      )
      (ok true)
    )
  )
)

;; Update produce quantity (farmer only)
(define-public (update-produce-quantity (listing-id uint) (new-quantity uint))
  (let
    (
      (caller tx-sender)
      (listing (unwrap! (map-get? produce-listings listing-id) err-produce-not-found))
    )
    (asserts! (is-eq caller (get farmer listing)) err-unauthorized)
    (asserts! (>= new-quantity u0) err-invalid-amount)
    
    (map-set produce-listings listing-id (merge listing {
      quantity-available: new-quantity,
      is-available: (> new-quantity u0)
    }))
    (ok true)
  )
)

;; Transfer governance tokens between farmers
(define-public (transfer-tokens (recipient principal) (amount uint))
  (let
    (
      (sender tx-sender)
      (sender-data (unwrap! (map-get? farmers sender) err-not-registered))
      (recipient-data (unwrap! (map-get? farmers recipient) err-not-registered))
      (sender-balance (get governance-tokens sender-data))
    )
    (asserts! (>= sender-balance amount) err-insufficient-tokens)
    (asserts! (> amount u0) err-invalid-amount)
    
    (map-set farmers sender (merge sender-data {
      governance-tokens: (- sender-balance amount)
    }))
    
    (map-set farmers recipient (merge recipient-data {
      governance-tokens: (+ (get governance-tokens recipient-data) amount)
    }))
    
    (ok true)
  )
)

;; Deactivate farmer account
(define-public (deactivate-farmer-account)
  (let
    (
      (caller tx-sender)
      (farmer-data (unwrap! (map-get? farmers caller) err-not-registered))
    )
    (map-set farmers caller (merge farmer-data {
      is-active: false
    }))
    (ok true)
  )
)

;; Reactivate farmer account
(define-public (reactivate-farmer-account)
  (let
    (
      (caller tx-sender)
      (farmer-data (unwrap! (map-get? farmers caller) err-not-registered))
    )
    (map-set farmers caller (merge farmer-data {
      is-active: true
    }))
    (ok true)
  )
)

;; title: farmer-marketplace
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

