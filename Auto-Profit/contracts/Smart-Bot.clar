;; DeFi Multi-Exchange Arbitrage Bot Smart Contract
;;
;; This smart contract provides an automated arbitrage trading system that identifies
;; and executes profitable trades across multiple decentralized exchanges. It monitors
;; real-time price differences, validates profitability after fees, manages user portfolios,
;; and executes cross-exchange arbitrage transactions with built-in risk controls.

;; Contract deployer address stored at deployment
(define-constant contract-deployer tx-sender)

;; Error codes for access control and authorization failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u1001))

;; Error codes for balance and amount validation failures
(define-constant ERR-INSUFFICIENT-TOKEN-BALANCE (err u1002))
(define-constant ERR-INVALID-TRADE-AMOUNT (err u1003))

;; Error codes for price and profitability failures
(define-constant ERR-EXCESSIVE-PRICE-SLIPPAGE (err u1004))
(define-constant ERR-UNPROFITABLE-ARBITRAGE-TRADE (err u1005))

;; Error codes for exchange and trading pair validation failures
(define-constant ERR-TRADING-VENUE-NOT-REGISTERED (err u1006))
(define-constant ERR-TOKEN-PAIR-UNAVAILABLE (err u1007))

;; Error codes for execution and liquidity failures
(define-constant ERR-TRADE-EXECUTION-FAILURE (err u1008))
(define-constant ERR-INSUFFICIENT-MARKET-LIQUIDITY (err u1009))

;; Error codes for input validation failures
(define-constant ERR-INVALID-TRADING-VENUE-IDENTIFIER (err u1010))
(define-constant ERR-INVALID-INPUT-PARAMETERS (err u1011))
(define-constant ERR-INVALID-STRING-LENGTH (err u1012))
(define-constant ERR-INVALID-DECIMAL-PRECISION (err u1013))

;; Minimum profit margin required for arbitrage execution (0.75%)
(define-constant min-arbitrage-profit-bps u75)

;; Maximum acceptable price slippage during trade execution (2.5%)
(define-constant max-acceptable-slippage-bps u250)

;; Denominator for basis point calculations (1 basis point = 0.01%)
(define-constant basis-points-denominator u10000)

;; Maximum allowed length for string inputs
(define-constant max-string-length u64)

;; Maximum decimal precision for token amounts
(define-constant max-decimal-precision u18)

;; Maximum trading fee rate in basis points (20%)
(define-constant max-fee-rate-bps u2000)

;; Maximum gas price allowed for transactions
(define-constant max-gas-price u100000)

;; Maximum venue identifier value
(define-constant max-venue-id u1000000)

;; Maximum opportunity identifier value
(define-constant max-opportunity-id u1000000)

;; Maximum trade amount allowed (max uint128)
(define-constant max-trade-amount u340282366920938463463374607431768211455)

;; Tracks whether the arbitrage engine is currently active
(define-data-var is-engine-active bool true)

;; Cumulative volume of all trades executed through the system
(define-data-var total-volume-traded uint u0)

;; Total profits generated from all arbitrage trades
(define-data-var total-profits-earned uint u0)

;; Current estimated gas price for network transactions
(define-data-var gas-price-estimate uint u1500)

;; Counter for generating unique venue identifiers
(define-data-var next-venue-id uint u1)

;; Counter for generating unique opportunity identifiers
(define-data-var next-opportunity-id uint u1)

;; Counter for generating unique transaction identifiers
(define-data-var next-transaction-id uint u1)

;; Stores information about registered trading venues (exchanges)
(define-map trading-venues
  { venue-id: uint }
  {
    platform-name: (string-ascii 64),
    is-active: bool,
    fee-rate-bps: uint,
    last-update-height: uint,
    volume-processed: uint
  }
)

;; Stores market data for token pairs on each exchange
(define-map market-pricing
  { 
    venue-id: uint, 
    token-a: principal, 
    token-b: principal 
  }
  {
    exchange-rate: uint,
    liquidity-available: uint,
    last-price-update: uint,
    token-a-decimals: uint,
    token-b-decimals: uint,
    daily-volume: uint
  }
)

;; Stores detected arbitrage opportunities with profit calculations
(define-map arbitrage-opportunities
  { opportunity-id: uint }
  {
    buy-venue-id: uint,
    sell-venue-id: uint,
    base-token: principal,
    quote-token: principal,
    price-difference: uint,
    net-profit-bps: uint,
    discovered-at-height: uint,
    is-executed: bool,
    max-trade-size: uint
  }
)

;; Tracks user token balances within the arbitrage system
(define-map user-balances
  { owner: principal, token: principal }
  { balance: uint }
)

;; Records history of executed arbitrage transactions
(define-map transaction-records
  { tx-id: uint }
  {
    trader: principal,
    opportunity-id: uint,
    amount-traded: uint,
    profit-realized: uint,
    executed-at-height: uint,
    gas-consumed: uint
  }
)

;; Validates that a string is not empty and within length limits
(define-private (is-valid-string (input (string-ascii 64)))
  (let ((length (len input)))
    (and (> length u0) (<= length max-string-length))
  )
)

;; Validates that a venue ID is within acceptable range
(define-private (is-valid-venue-id (venue-id uint))
  (and (> venue-id u0) (<= venue-id max-venue-id))
)

;; Validates that an opportunity ID is within acceptable range
(define-private (is-valid-opportunity-id (opp-id uint))
  (and (> opp-id u0) (<= opp-id max-opportunity-id))
)

;; Validates that a fee rate is within acceptable limits
(define-private (is-valid-fee-rate (fee-bps uint))
  (<= fee-bps max-fee-rate-bps)
)

;; Validates that decimal precision is within acceptable range
(define-private (is-valid-decimal-precision (decimals uint))
  (<= decimals max-decimal-precision)
)

;; Validates that a trade amount is positive and within limits
(define-private (is-valid-trade-amount (amount uint))
  (and (> amount u0) (<= amount max-trade-amount))
)

;; Validates that a gas price is positive and within limits
(define-private (is-valid-gas-price (gas uint))
  (and (> gas u0) (<= gas max-gas-price))
)

;; Validates that an exchange rate is positive
(define-private (is-valid-exchange-rate (rate uint))
  (> rate u0)
)

;; Validates that liquidity depth is positive
(define-private (is-valid-liquidity (liquidity uint))
  (> liquidity u0)
)

;; Validates that a principal address is not the contract itself
(define-private (is-valid-principal (address principal))
  (not (is-eq address (as-contract tx-sender)))
)

;; Validates that two token addresses are different
(define-private (are-tokens-different (token-a principal) (token-b principal))
  (not (is-eq token-a token-b))
)

;; Checks if the caller is the contract deployer
(define-private (is-contract-owner)
  (is-eq tx-sender contract-deployer)
)

;; Calculates a percentage of an amount using basis points
(define-private (calculate-bps-amount (amount uint) (bps uint))
  (/ (* amount bps) basis-points-denominator)
)

;; Calculates the absolute difference between two values
(define-private (get-absolute-difference (value-a uint) (value-b uint))
  (if (>= value-a value-b) 
    (- value-a value-b) 
    (- value-b value-a))
)

;; Calculates profit margin in basis points between two prices
(define-private (calculate-profit-margin-bps (lower-price uint) (higher-price uint))
  (if (> higher-price lower-price)
    (/ (* (- higher-price lower-price) basis-points-denominator) lower-price)
    u0
  )
)

;; Validates that liquidity is sufficient for the trade size
(define-private (has-sufficient-liquidity (liquidity uint) (trade-size uint))
  (>= liquidity (* trade-size u5))
)

;; Returns the smaller of two values
(define-private (get-min-value (a uint) (b uint))
  (if (<= a b) a b)
)

;; Returns the larger of two values
(define-private (get-max-value (a uint) (b uint))
  (if (>= a b) a b)
)

;; Registers a new trading venue (exchange) in the system
;; Only the contract deployer can register new venues
(define-public (register-venue 
                (platform-name (string-ascii 64)) 
                (fee-bps uint))
  (let ((new-id (var-get next-venue-id)))
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-string platform-name) ERR-INVALID-STRING-LENGTH)
    (asserts! (is-valid-fee-rate fee-bps) ERR-INVALID-TRADE-AMOUNT)
    
    (map-set trading-venues
      { venue-id: new-id }
      {
        platform-name: platform-name,
        is-active: true,
        fee-rate-bps: fee-bps,
        last-update-height: block-height,
        volume-processed: u0
      }
    )
    
    (var-set next-venue-id (+ new-id u1))
    (ok new-id)
  )
)

;; Enables or disables a trading venue
;; Only the contract deployer can modify venue status
(define-public (set-venue-status 
                (venue-id uint) 
                (active bool))
  (let ((venue (map-get? trading-venues { venue-id: venue-id })))
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-venue-id venue-id) ERR-INVALID-TRADING-VENUE-IDENTIFIER)
    (asserts! (is-some venue) ERR-TRADING-VENUE-NOT-REGISTERED)
    
    (map-set trading-venues
      { venue-id: venue-id }
      (merge (unwrap-panic venue)
             { 
               is-active: active, 
               last-update-height: block-height 
             })
    )
    (ok true)
  )
)

;; Updates the price and liquidity information for a token pair on a venue
;; Only the contract deployer can update market data
(define-public (update-market-data 
                (venue-id uint) 
                (token-a principal) 
                (token-b principal)
                (rate uint) 
                (liquidity uint) 
                (decimals-a uint) 
                (decimals-b uint))
  (let ((venue (map-get? trading-venues { venue-id: venue-id })))
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-venue-id venue-id) ERR-INVALID-TRADING-VENUE-IDENTIFIER)
    (asserts! (is-valid-principal token-a) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-principal token-b) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (are-tokens-different token-a token-b) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-exchange-rate rate) ERR-INVALID-TRADE-AMOUNT)
    (asserts! (is-valid-liquidity liquidity) ERR-INSUFFICIENT-MARKET-LIQUIDITY)
    (asserts! (is-valid-decimal-precision decimals-a) ERR-INVALID-DECIMAL-PRECISION)
    (asserts! (is-valid-decimal-precision decimals-b) ERR-INVALID-DECIMAL-PRECISION)
    (asserts! (is-some venue) ERR-TRADING-VENUE-NOT-REGISTERED)
    
    (map-set market-pricing
      { 
        venue-id: venue-id, 
        token-a: token-a, 
        token-b: token-b 
      }
      {
        exchange-rate: rate,
        liquidity-available: liquidity,
        last-price-update: block-height,
        token-a-decimals: decimals-a,
        token-b-decimals: decimals-b,
        daily-volume: u0
      }
    )
    (ok true)
  )
)

;; Scans for arbitrage opportunities between two venues for a token pair
;; Creates a new opportunity record if profit threshold is met
(define-public (detect-arbitrage 
                (buy-venue uint) 
                (sell-venue uint) 
                (base-token principal) 
                (quote-token principal))
  (let (
    (buy-market (map-get? market-pricing 
                         { venue-id: buy-venue, 
                           token-a: base-token, 
                           token-b: quote-token }))
    (sell-market (map-get? market-pricing 
                          { venue-id: sell-venue, 
                            token-a: base-token, 
                            token-b: quote-token }))
    (buy-venue-info (map-get? trading-venues { venue-id: buy-venue }))
    (sell-venue-info (map-get? trading-venues { venue-id: sell-venue }))
  )
    (asserts! (is-valid-venue-id buy-venue) ERR-INVALID-TRADING-VENUE-IDENTIFIER)
    (asserts! (is-valid-venue-id sell-venue) ERR-INVALID-TRADING-VENUE-IDENTIFIER)
    (asserts! (is-valid-principal base-token) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-principal quote-token) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (are-tokens-different base-token quote-token) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (and (is-some buy-market) (is-some sell-market)) ERR-TOKEN-PAIR-UNAVAILABLE)
    (asserts! (and (is-some buy-venue-info) (is-some sell-venue-info)) ERR-TRADING-VENUE-NOT-REGISTERED)
    (asserts! (and (get is-active (unwrap-panic buy-venue-info)) 
                   (get is-active (unwrap-panic sell-venue-info))) 
              ERR-INVALID-TRADING-VENUE-IDENTIFIER)
    
    (let (
      (buy-rate (get exchange-rate (unwrap-panic buy-market)))
      (sell-rate (get exchange-rate (unwrap-panic sell-market)))
      (buy-liquidity (get liquidity-available (unwrap-panic buy-market)))
      (sell-liquidity (get liquidity-available (unwrap-panic sell-market)))
      (buy-fee (get fee-rate-bps (unwrap-panic buy-venue-info)))
      (sell-fee (get fee-rate-bps (unwrap-panic sell-venue-info)))
      (price-diff (get-absolute-difference buy-rate sell-rate))
      (gross-profit-bps (calculate-profit-margin-bps
                         (get-min-value buy-rate sell-rate)
                         (get-max-value buy-rate sell-rate)))
      (total-fees (+ buy-fee sell-fee))
      (net-profit-bps (if (> gross-profit-bps total-fees)
                        (- gross-profit-bps total-fees) u0))
      (max-size (get-min-value buy-liquidity sell-liquidity))
    )
      (if (>= net-profit-bps min-arbitrage-profit-bps)
        (let ((opp-id (var-get next-opportunity-id)))
          (map-set arbitrage-opportunities
            { opportunity-id: opp-id }
            {
              buy-venue-id: buy-venue,
              sell-venue-id: sell-venue,
              base-token: base-token,
              quote-token: quote-token,
              price-difference: price-diff,
              net-profit-bps: net-profit-bps,
              discovered-at-height: block-height,
              is-executed: false,
              max-trade-size: max-size
            }
          )
          (var-set next-opportunity-id (+ opp-id u1))
          (ok opp-id)
        )
        ERR-UNPROFITABLE-ARBITRAGE-TRADE
      )
    )
  )
)

;; Executes a detected arbitrage opportunity with specified amount
;; Validates profitability and executes cross-venue trade
(define-public (execute-arbitrage 
                (opportunity-id uint) 
                (trade-amount uint))
  (let (
    (opportunity (map-get? arbitrage-opportunities { opportunity-id: opportunity-id }))
  )
    (asserts! (var-get is-engine-active) ERR-TRADE-EXECUTION-FAILURE)
    (asserts! (is-valid-opportunity-id opportunity-id) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-trade-amount trade-amount) ERR-INVALID-TRADE-AMOUNT)
    (asserts! (is-some opportunity) ERR-UNPROFITABLE-ARBITRAGE-TRADE)
    
    (let (
      (opp (unwrap-panic opportunity))
      (buy-venue (get buy-venue-id opp))
      (sell-venue (get sell-venue-id opp))
      (base-token (get base-token opp))
      (quote-token (get quote-token opp))
      (profit-bps (get net-profit-bps opp))
      (max-size (get max-trade-size opp))
    )
      (asserts! (not (get is-executed opp)) ERR-TRADE-EXECUTION-FAILURE)
      (asserts! (<= trade-amount max-size) ERR-INVALID-TRADE-AMOUNT)
      
      (try! (execute-cross-venue-trade 
             buy-venue 
             sell-venue 
             base-token 
             quote-token 
             trade-amount))
      
      (map-set arbitrage-opportunities
        { opportunity-id: opportunity-id }
        (merge opp { is-executed: true })
      )
      
      (var-set total-volume-traded 
               (+ (var-get total-volume-traded) trade-amount))
      (var-set total-profits-earned 
               (+ (var-get total-profits-earned) profit-bps))
      
      (let ((tx-id (var-get next-transaction-id)))
        (map-set transaction-records
          { tx-id: tx-id }
          {
            trader: tx-sender,
            opportunity-id: opportunity-id,
            amount-traded: trade-amount,
            profit-realized: profit-bps,
            executed-at-height: block-height,
            gas-consumed: (var-get gas-price-estimate)
          }
        )
        (var-set next-transaction-id (+ tx-id u1))
      )
      
      (ok true)
    )
  )
)

;; Executes the actual buy and sell orders across two venues
(define-private (execute-cross-venue-trade 
                (buy-venue uint) 
                (sell-venue uint) 
                (base-token principal) 
                (quote-token principal) 
                (amount uint))
  (let (
    (buy-market (unwrap! (map-get? market-pricing 
                                  { venue-id: buy-venue, 
                                    token-a: base-token, 
                                    token-b: quote-token }) 
                         ERR-TOKEN-PAIR-UNAVAILABLE))
    (sell-market (unwrap! (map-get? market-pricing 
                                   { venue-id: sell-venue, 
                                     token-a: base-token, 
                                     token-b: quote-token }) 
                          ERR-TOKEN-PAIR-UNAVAILABLE))
    (buy-rate (get exchange-rate buy-market))
    (sell-rate (get exchange-rate sell-market))
  )
    (if (< buy-rate sell-rate)
      (begin
        (try! (execute-buy buy-venue base-token quote-token amount buy-rate))
        (try! (execute-sell sell-venue base-token quote-token amount sell-rate))
        (ok true)
      )
      (begin
        (try! (execute-buy sell-venue base-token quote-token amount sell-rate))
        (try! (execute-sell buy-venue base-token quote-token amount buy-rate))
        (ok true)
      )
    )
  )
)

;; Executes a buy order on a specific venue
(define-private (execute-buy 
                (venue-id uint) 
                (base-token principal) 
                (quote-token principal) 
                (amount uint) 
                (rate uint))
  (let (
    (cost (* amount rate))
    (quote-balance (default-to u0 (get balance 
                                   (map-get? user-balances 
                                            { owner: tx-sender, 
                                              token: quote-token }))))
  )
    (asserts! (>= quote-balance cost) ERR-INSUFFICIENT-TOKEN-BALANCE)
    
    (map-set user-balances
      { owner: tx-sender, token: quote-token }
      { balance: (- quote-balance cost) }
    )
    
    (map-set user-balances
      { owner: tx-sender, token: base-token }
      { balance: (+ (default-to u0 (get balance 
                                    (map-get? user-balances 
                                             { owner: tx-sender, 
                                               token: base-token }))) 
                   amount) }
    )
    
    (ok true)
  )
)

;; Executes a sell order on a specific venue
(define-private (execute-sell 
                (venue-id uint) 
                (base-token principal) 
                (quote-token principal) 
                (amount uint) 
                (rate uint))
  (let (
    (proceeds (* amount rate))
    (base-balance (default-to u0 (get balance 
                                  (map-get? user-balances 
                                           { owner: tx-sender, 
                                             token: base-token }))))
  )
    (asserts! (>= base-balance amount) ERR-INSUFFICIENT-TOKEN-BALANCE)
    
    (map-set user-balances
      { owner: tx-sender, token: base-token }
      { balance: (- base-balance amount) }
    )
    
    (map-set user-balances
      { owner: tx-sender, token: quote-token }
      { balance: (+ (default-to u0 (get balance 
                                    (map-get? user-balances 
                                             { owner: tx-sender, 
                                               token: quote-token }))) 
                   proceeds) }
    )
    
    (ok true)
  )
)

;; Deposits tokens into the user's portfolio for trading
(define-public (deposit-tokens (token principal) (amount uint))
  (begin
    (asserts! (is-valid-principal token) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-trade-amount amount) ERR-INVALID-TRADE-AMOUNT)
    
    (map-set user-balances
      { owner: tx-sender, token: token }
      { balance: (+ (default-to u0 (get balance 
                                    (map-get? user-balances 
                                             { owner: tx-sender, 
                                               token: token }))) 
                   amount) }
    )
    (ok true)
  )
)

;; Withdraws tokens from the user's portfolio
(define-public (withdraw-tokens (token principal) (amount uint))
  (let (
    (current-balance (default-to u0 (get balance 
                                     (map-get? user-balances 
                                              { owner: tx-sender, 
                                                token: token }))))
  )
    (asserts! (is-valid-principal token) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-trade-amount amount) ERR-INVALID-TRADE-AMOUNT)
    (asserts! (>= current-balance amount) ERR-INSUFFICIENT-TOKEN-BALANCE)
    
    (map-set user-balances
      { owner: tx-sender, token: token }
      { balance: (- current-balance amount) }
    )
    (ok true)
  )
)

;; Enables or disables the arbitrage engine
(define-public (set-engine-status (active bool))
  (begin
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set is-engine-active active)
    (ok true)
  )
)

;; Updates the gas price estimate used for cost calculations
(define-public (update-gas-estimate (new-gas uint))
  (begin
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-gas-price new-gas) ERR-INVALID-INPUT-PARAMETERS)
    (var-set gas-price-estimate new-gas)
    (ok true)
  )
)

;; Emergency shutdown function to halt all trading
(define-public (emergency-shutdown)
  (begin
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set is-engine-active false)
    (ok true)
  )
)

;; Retrieves information about a registered venue
(define-read-only (get-venue-info (venue-id uint))
  (if (is-valid-venue-id venue-id)
    (map-get? trading-venues { venue-id: venue-id })
    none
  )
)

;; Retrieves market data for a token pair on a venue
(define-read-only (get-market-data 
                  (venue-id uint) 
                  (token-a principal) 
                  (token-b principal))
  (if (and (is-valid-venue-id venue-id)
           (is-valid-principal token-a)
           (is-valid-principal token-b)
           (are-tokens-different token-a token-b))
    (map-get? market-pricing 
             { venue-id: venue-id, 
               token-a: token-a, 
               token-b: token-b })
    none
  )
)

;; Retrieves details of a detected arbitrage opportunity
(define-read-only (get-opportunity-details (opportunity-id uint))
  (if (is-valid-opportunity-id opportunity-id)
    (map-get? arbitrage-opportunities { opportunity-id: opportunity-id })
    none
  )
)

;; Retrieves a user's token balance in the system
(define-read-only (get-user-balance (owner principal) (token principal))
  (default-to u0 (get balance 
                  (map-get? user-balances 
                           { owner: owner, 
                             token: token })))
)

;; Retrieves a transaction record by ID
(define-read-only (get-transaction-record (tx-id uint))
  (map-get? transaction-records { tx-id: tx-id })
)

;; Retrieves comprehensive system statistics
(define-read-only (get-system-stats)
  {
    is-active: (var-get is-engine-active),
    total-volume: (var-get total-volume-traded),
    total-profits: (var-get total-profits-earned),
    gas-estimate: (var-get gas-price-estimate),
    next-opportunity-id: (var-get next-opportunity-id),
    next-venue-id: (var-get next-venue-id),
    next-tx-id: (var-get next-transaction-id),
    min-profit-threshold: min-arbitrage-profit-bps,
    max-slippage: max-acceptable-slippage-bps
  }
)

;; Calculates potential profit from an arbitrage trade
(define-read-only (calculate-arbitrage-profit 
                  (buy-price uint) 
                  (sell-price uint) 
                  (volume uint) 
                  (buy-fee uint) 
                  (sell-fee uint))
  (if (and (is-valid-exchange-rate buy-price) 
           (is-valid-exchange-rate sell-price) 
           (is-valid-trade-amount volume)
           (is-valid-fee-rate buy-fee)
           (is-valid-fee-rate sell-fee))
    (let (
      (gross-profit (if (> sell-price buy-price) 
                      (* (- sell-price buy-price) volume) u0))
      (total-fees (+ (calculate-bps-amount (* buy-price volume) buy-fee) 
                    (calculate-bps-amount (* sell-price volume) sell-fee)))
    )
      (if (> gross-profit total-fees) 
        (- gross-profit total-fees) u0)
    )
    u0
  )
)

;; Validates whether an arbitrage opportunity is profitable
(define-read-only (is-opportunity-viable 
                  (buy-price uint) 
                  (sell-price uint) 
                  (buy-fee uint) 
                  (sell-fee uint))
  (if (and (is-valid-exchange-rate buy-price) 
           (is-valid-exchange-rate sell-price) 
           (is-valid-fee-rate buy-fee)
           (is-valid-fee-rate sell-fee))
    (let (
      (profit-margin (calculate-profit-margin-bps 
                     (get-min-value buy-price sell-price) 
                     (get-max-value buy-price sell-price)))
      (total-fees (+ buy-fee sell-fee))
      (net-profit (if (> profit-margin total-fees) (- profit-margin total-fees) u0))
    )
      (>= net-profit min-arbitrage-profit-bps)
    )
    false
  )
)

;; Returns the total number of registered venues
(define-read-only (get-venue-count)
  (- (var-get next-venue-id) u1)
)

;; Returns the total number of detected opportunities
(define-read-only (get-opportunity-count)
  (- (var-get next-opportunity-id) u1)
)

;; Returns the total number of executed transactions
(define-read-only (get-transaction-count)
  (- (var-get next-transaction-id) u1)
)

;; Validates all inputs for opportunity scanning
(define-read-only (validate-scan-inputs 
                  (buy-venue uint) 
                  (sell-venue uint) 
                  (base-token principal) 
                  (quote-token principal))
  (and (is-valid-venue-id buy-venue)
       (is-valid-venue-id sell-venue)
       (is-valid-principal base-token)
       (is-valid-principal quote-token)
       (not (is-eq buy-venue sell-venue))
       (are-tokens-different base-token quote-token))
)

;; Checks if a venue is currently active
(define-read-only (is-venue-active (venue-id uint))
  (match (map-get? trading-venues { venue-id: venue-id })
    venue-info (get is-active venue-info)
    false
  )
)

;; Retrieves the fee rate for a venue
(define-read-only (get-venue-fee (venue-id uint))
  (match (map-get? trading-venues { venue-id: venue-id })
    venue-info (some (get fee-rate-bps venue-info))
    none
  )
)