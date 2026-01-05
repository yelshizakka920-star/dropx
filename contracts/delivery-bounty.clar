;; DropX - On-Chain Delivery Bounty System
;; A decentralized platform for delivery bounties with verification and payment

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-payment (err u105))
(define-constant err-already-claimed (err u106))
(define-constant err-not-claimed (err u107))
(define-constant err-not-completed (err u108))
(define-constant err-already-verified (err u109))
(define-constant err-dispute-active (err u110))
(define-constant err-invalid-amount (err u111))
(define-constant err-not-courier (err u112))
(define-constant err-dispute-expired (err u113))
(define-constant err-cannot-cancel (err u114))
(define-constant err-verification-timeout (err u115))

;; Minimum bounty amount in microstacks (0.1 STX)
(define-constant min-bounty-amount u100000)

;; Platform fee percentage (2%)
(define-constant platform-fee-percent u2)

;; Time limits in blocks
(define-constant dispute-period u144) ;; ~24 hours
(define-constant verification-timeout u1008) ;; ~7 days

;; Data Variables
(define-data-var delivery-nonce uint u0)
(define-data-var courier-nonce uint u0)
(define-data-var dispute-nonce uint u0)
(define-data-var platform-balance uint u0)

;; Delivery Status
(define-constant status-created u0)
(define-constant status-claimed u1)
(define-constant status-in-transit u2)
(define-constant status-completed u3)
(define-constant status-verified u4)
(define-constant status-disputed u5)
(define-constant status-cancelled u6)

;; Data Maps

;; Delivery record
(define-map deliveries
    { delivery-id: uint }
    {
        sender: principal,
        courier: (optional principal),
        pickup-location: (string-ascii 100),
        dropoff-location: (string-ascii 100),
        item-description: (string-ascii 200),
        bounty-amount: uint,
        status: uint,
        created-at: uint,
        claimed-at: (optional uint),
        completed-at: (optional uint),
        verified-at: (optional uint),
        proof-hash: (optional (string-ascii 64))
    }
)

;; Courier registration and profile
(define-map couriers
    { courier: principal }
    {
        name: (string-ascii 50),
        registered-at: uint,
        active: bool,
        total-deliveries: uint,
        successful-deliveries: uint,
        rating: uint
    }
)

;; Delivery statistics per courier
(define-map courier-stats
    { courier: principal }
    {
        completed: uint,
        verified: uint,
        disputed: uint,
        cancelled: uint
    }
)

;; Dispute records
(define-map disputes
    { dispute-id: uint }
    {
        delivery-id: uint,
        initiator: principal,
        reason: (string-ascii 200),
        created-at: uint,
        resolved: bool,
        resolution: (optional (string-ascii 200))
    }
)

;; Delivery to dispute mapping
(define-map delivery-disputes
    { delivery-id: uint }
    { dispute-id: uint }
)

;; Read-only functions

;; Get delivery details
(define-read-only (get-delivery (delivery-id uint))
    (map-get? deliveries { delivery-id: delivery-id })
)

;; Get courier profile
(define-read-only (get-courier (courier principal))
    (map-get? couriers { courier: courier })
)

;; Get courier statistics
(define-read-only (get-courier-stats (courier principal))
    (map-get? courier-stats { courier: courier })
)

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes { dispute-id: dispute-id })
)

;; Get current delivery nonce
(define-read-only (get-delivery-nonce)
    (ok (var-get delivery-nonce))
)

;; Get platform balance
(define-read-only (get-platform-balance)
    (ok (var-get platform-balance))
)

;; Check if courier is registered
(define-read-only (is-courier-registered (courier principal))
    (is-some (map-get? couriers { courier: courier }))
)

;; Calculate platform fee
(define-read-only (calculate-platform-fee (amount uint))
    (ok (/ (* amount platform-fee-percent) u100))
)

;; Calculate courier payment (bounty minus platform fee)
(define-read-only (calculate-courier-payment (amount uint))
    (let
        (
            (fee (/ (* amount platform-fee-percent) u100))
        )
        (ok (- amount fee))
    )
)

;; Check if delivery can be cancelled
(define-read-only (can-cancel-delivery (delivery-id uint))
    (match (map-get? deliveries { delivery-id: delivery-id })
        delivery
        (ok (is-eq (get status delivery) status-created))
        (ok false)
    )
)

;; Check if verification has timed out
(define-read-only (has-verification-timeout (delivery-id uint) (current-height uint))
    (match (map-get? deliveries { delivery-id: delivery-id })
        delivery
        (match (get completed-at delivery)
            completed-block
            (ok (> (- current-height completed-block) verification-timeout))
            (ok false)
        )
        (ok false)
    )
)

;; Public functions

;; Register as a courier
(define-public (register-courier (name (string-ascii 50)))
    (let
        (
            (caller tx-sender)
        )
        (asserts! (is-none (map-get? couriers { courier: caller })) err-already-exists)
        (map-set couriers
            { courier: caller }
            {
                name: name,
                registered-at: stacks-block-height,
                active: true,
                total-deliveries: u0,
                successful-deliveries: u0,
                rating: u100
            }
        )
        (map-set courier-stats
            { courier: caller }
            {
                completed: u0,
                verified: u0,
                disputed: u0,
                cancelled: u0
            }
        )
        (ok true)
    )
)

;; Update courier active status
(define-public (set-courier-active (active bool))
    (let
        (
            (caller tx-sender)
        )
        (match (map-get? couriers { courier: caller })
            courier-data
            (begin
                (map-set couriers
                    { courier: caller }
                    (merge courier-data { active: active })
                )
                (ok true)
            )
            err-not-found
        )
    )
)

;; Create a new delivery bounty
(define-public (create-delivery
    (pickup-location (string-ascii 100))
    (dropoff-location (string-ascii 100))
    (item-description (string-ascii 200))
    (bounty-amount uint)
)
    (let
        (
            (delivery-id (var-get delivery-nonce))
            (caller tx-sender)
        )
        (asserts! (>= bounty-amount min-bounty-amount) err-invalid-amount)
        (try! (stx-transfer? bounty-amount caller (as-contract tx-sender)))
        (map-set deliveries
            { delivery-id: delivery-id }
            {
                sender: caller,
                courier: none,
                pickup-location: pickup-location,
                dropoff-location: dropoff-location,
                item-description: item-description,
                bounty-amount: bounty-amount,
                status: status-created,
                created-at: stacks-block-height,
                claimed-at: none,
                completed-at: none,
                verified-at: none,
                proof-hash: none
            }
        )
        (var-set delivery-nonce (+ delivery-id u1))
        (ok delivery-id)
    )
)

;; Claim a delivery
(define-public (claim-delivery (delivery-id uint))
    (let
        (
            (caller tx-sender)
        )
        (asserts! (is-courier-registered caller) err-not-courier)
        (match (map-get? deliveries { delivery-id: delivery-id })
            delivery
            (begin
                (asserts! (is-eq (get status delivery) status-created) err-invalid-status)
                (match (map-get? couriers { courier: caller })
                    courier-data
                    (begin
                        (asserts! (get active courier-data) err-unauthorized)
                        (map-set deliveries
                            { delivery-id: delivery-id }
                            (merge delivery {
                                courier: (some caller),
                                status: status-claimed,
                                claimed-at: (some stacks-block-height)
                            })
                        )
                        (map-set couriers
                            { courier: caller }
                            (merge courier-data {
                                total-deliveries: (+ (get total-deliveries courier-data) u1)
                            })
                        )
                        (ok true)
                    )
                    err-not-courier
                )
            )
            err-not-found
        )
    )
)

;; Update delivery status to in-transit
(define-public (start-delivery (delivery-id uint))
    (let
        (
            (caller tx-sender)
        )
        (match (map-get? deliveries { delivery-id: delivery-id })
            delivery
            (begin
                (asserts! (is-eq (get status delivery) status-claimed) err-invalid-status)
                (asserts! (is-eq (some caller) (get courier delivery)) err-unauthorized)
                (map-set deliveries
                    { delivery-id: delivery-id }
                    (merge delivery { status: status-in-transit })
                )
                (ok true)
            )
            err-not-found
        )
    )
)

;; Complete a delivery
(define-public (complete-delivery (delivery-id uint) (proof-hash (string-ascii 64)))
    (let
        (
            (caller tx-sender)
        )
        (match (map-get? deliveries { delivery-id: delivery-id })
            delivery
            (begin
                (asserts! (or 
                    (is-eq (get status delivery) status-claimed)
                    (is-eq (get status delivery) status-in-transit)
                ) err-invalid-status)
                (asserts! (is-eq (some caller) (get courier delivery)) err-unauthorized)
                (map-set deliveries
                    { delivery-id: delivery-id }
                    (merge delivery {
                        status: status-completed,
                        completed-at: (some stacks-block-height),
                        proof-hash: (some proof-hash)
                    })
                )
                (match (map-get? courier-stats { courier: caller })
                    stats
                    (map-set courier-stats
                        { courier: caller }
                        (merge stats { completed: (+ (get completed stats) u1) })
                    )
                    true
                )
                (ok true)
            )
            err-not-found
        )
    )
)

;; Verify delivery and release payment
(define-public (verify-delivery (delivery-id uint))
    (let
        (
            (caller tx-sender)
        )
        (match (map-get? deliveries { delivery-id: delivery-id })
            delivery
            (begin
                (asserts! (is-eq (get sender delivery) caller) err-unauthorized)
                (asserts! (is-eq (get status delivery) status-completed) err-invalid-status)
                (let
                    (
                        (bounty (get bounty-amount delivery))
                        (platform-fee (/ (* bounty platform-fee-percent) u100))
                        (courier-payment (- bounty platform-fee))
                        (courier-principal (unwrap! (get courier delivery) err-not-courier))
                    )
                    (try! (as-contract (stx-transfer? courier-payment tx-sender courier-principal)))
                    (var-set platform-balance (+ (var-get platform-balance) platform-fee))
                    (map-set deliveries
                        { delivery-id: delivery-id }
                        (merge delivery {
                            status: status-verified,
                            verified-at: (some stacks-block-height)
                        })
                    )
                    (match (map-get? couriers { courier: courier-principal })
                        courier-data
                        (map-set couriers
                            { courier: courier-principal }
                            (merge courier-data {
                                successful-deliveries: (+ (get successful-deliveries courier-data) u1)
                            })
                        )
                        true
                    )
                    (match (map-get? courier-stats { courier: courier-principal })
                        stats
                        (map-set courier-stats
                            { courier: courier-principal }
                            (merge stats { verified: (+ (get verified stats) u1) })
                        )
                        true
                    )
                    (ok true)
                )
            )
            err-not-found
        )
    )
)

;; Auto-verify delivery after timeout
(define-public (auto-verify-delivery (delivery-id uint))
    (match (map-get? deliveries { delivery-id: delivery-id })
        delivery
        (begin
            (asserts! (is-eq (get status delivery) status-completed) err-invalid-status)
            (match (get completed-at delivery)
                completed-block
                (begin
                    (asserts! (> (- stacks-block-height completed-block) verification-timeout) err-verification-timeout)
                    (let
                        (
                            (bounty (get bounty-amount delivery))
                            (platform-fee (/ (* bounty platform-fee-percent) u100))
                            (courier-payment (- bounty platform-fee))
                            (courier-principal (unwrap! (get courier delivery) err-not-courier))
                        )
                        (try! (as-contract (stx-transfer? courier-payment tx-sender courier-principal)))
                        (var-set platform-balance (+ (var-get platform-balance) platform-fee))
                        (map-set deliveries
                            { delivery-id: delivery-id }
                            (merge delivery {
                                status: status-verified,
                                verified-at: (some stacks-block-height)
                            })
                        )
                        (match (map-get? couriers { courier: courier-principal })
                            courier-data
                            (map-set couriers
                                { courier: courier-principal }
                                (merge courier-data {
                                    successful-deliveries: (+ (get successful-deliveries courier-data) u1)
                                })
                            )
                            true
                        )
                        (match (map-get? courier-stats { courier: courier-principal })
                            stats
                            (map-set courier-stats
                                { courier: courier-principal }
                                (merge stats { verified: (+ (get verified stats) u1) })
                            )
                            true
                        )
                        (ok true)
                    )
                )
                err-not-completed
            )
        )
        err-not-found
    )
)

;; Raise a dispute
(define-public (raise-dispute (delivery-id uint) (reason (string-ascii 200)))
    (let
        (
            (caller tx-sender)
            (dispute-id (var-get dispute-nonce))
        )
        (match (map-get? deliveries { delivery-id: delivery-id })
            delivery
            (begin
                (asserts! (or
                    (is-eq (get sender delivery) caller)
                    (is-eq (some caller) (get courier delivery))
                ) err-unauthorized)
                (asserts! (is-eq (get status delivery) status-completed) err-invalid-status)
                (asserts! (is-none (map-get? delivery-disputes { delivery-id: delivery-id })) err-already-exists)
                (match (get completed-at delivery)
                    completed-block
                    (begin
                        (asserts! (<= (- stacks-block-height completed-block) dispute-period) err-dispute-expired)
                        (map-set disputes
                            { dispute-id: dispute-id }
                            {
                                delivery-id: delivery-id,
                                initiator: caller,
                                reason: reason,
                                created-at: stacks-block-height,
                                resolved: false,
                                resolution: none
                            }
                        )
                        (map-set delivery-disputes
                            { delivery-id: delivery-id }
                            { dispute-id: dispute-id }
                        )
                        (map-set deliveries
                            { delivery-id: delivery-id }
                            (merge delivery { status: status-disputed })
                        )
                        (var-set dispute-nonce (+ dispute-id u1))
                        (ok dispute-id)
                    )
                    err-not-completed
                )
            )
            err-not-found
        )
    )
)

;; Resolve dispute (contract owner only)
(define-public (resolve-dispute (dispute-id uint) (resolution (string-ascii 200)) (favor-courier bool))
    (let
        (
            (caller tx-sender)
        )
        (asserts! (is-eq caller contract-owner) err-owner-only)
        (match (map-get? disputes { dispute-id: dispute-id })
            dispute
            (begin
                (asserts! (not (get resolved dispute)) err-already-verified)
                (let
                    (
                        (delivery-id (get delivery-id dispute))
                    )
                    (match (map-get? deliveries { delivery-id: delivery-id })
                        delivery
                        (begin
                            (let
                                (
                                    (bounty (get bounty-amount delivery))
                                    (platform-fee (/ (* bounty platform-fee-percent) u100))
                                    (payment (- bounty platform-fee))
                                )
                                (if favor-courier
                                    (begin
                                        (let
                                            (
                                                (courier-principal (unwrap! (get courier delivery) err-not-courier))
                                            )
                                            (try! (as-contract (stx-transfer? payment tx-sender courier-principal)))
                                            (var-set platform-balance (+ (var-get platform-balance) platform-fee))
                                            (match (map-get? courier-stats { courier: courier-principal })
                                                stats
                                                (map-set courier-stats
                                                    { courier: courier-principal }
                                                    (merge stats { verified: (+ (get verified stats) u1) })
                                                )
                                                true
                                            )
                                        )
                                    )
                                    (begin
                                        (try! (as-contract (stx-transfer? bounty tx-sender (get sender delivery))))
                                        (match (get courier delivery)
                                            courier-principal
                                            (match (map-get? courier-stats { courier: courier-principal })
                                                stats
                                                (map-set courier-stats
                                                    { courier: courier-principal }
                                                    (merge stats { disputed: (+ (get disputed stats) u1) })
                                                )
                                                true
                                            )
                                            true
                                        )
                                    )
                                )
                                (map-set disputes
                                    { dispute-id: dispute-id }
                                    (merge dispute {
                                        resolved: true,
                                        resolution: (some resolution)
                                    })
                                )
                                (map-set deliveries
                                    { delivery-id: delivery-id }
                                    (merge delivery { status: status-verified })
                                )
                                (ok true)
                            )
                        )
                        err-not-found
                    )
                )
            )
            err-not-found
        )
    )
)

;; Cancel delivery (only if not claimed)
(define-public (cancel-delivery (delivery-id uint))
    (let
        (
            (caller tx-sender)
        )
        (match (map-get? deliveries { delivery-id: delivery-id })
            delivery
            (begin
                (asserts! (is-eq (get sender delivery) caller) err-unauthorized)
                (asserts! (is-eq (get status delivery) status-created) err-cannot-cancel)
                (try! (as-contract (stx-transfer? (get bounty-amount delivery) tx-sender caller)))
                (map-set deliveries
                    { delivery-id: delivery-id }
                    (merge delivery { status: status-cancelled })
                )
                (ok true)
            )
            err-not-found
        )
    )
)

;; Withdraw platform fees (contract owner only)
(define-public (withdraw-platform-fees (amount uint) (recipient principal))
    (let
        (
            (caller tx-sender)
            (balance (var-get platform-balance))
        )
        (asserts! (is-eq caller contract-owner) err-owner-only)
        (asserts! (<= amount balance) err-insufficient-payment)
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (var-set platform-balance (- balance amount))
        (ok true)
    )
)

;; title: delivery-bounty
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

