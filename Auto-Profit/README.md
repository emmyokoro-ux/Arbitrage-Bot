# DeFi Multi-Exchange Arbitrage Bot

## Overview

This smart contract provides an automated arbitrage trading system for decentralized exchanges (DEXs). It monitors price differences across multiple trading venues, validates profitability after fees, and executes cross-exchange arbitrage transactions with built-in risk controls.

## Features

- Multi-exchange price monitoring and comparison
- Automated arbitrage opportunity detection
- Risk-controlled trade execution
- User portfolio management
- Transaction history tracking
- Configurable profit thresholds and slippage limits
- Emergency shutdown capabilities

## Key Parameters

- **Minimum Arbitrage Profit**: 0.75% (75 basis points)
- **Maximum Slippage**: 2.5% (250 basis points)
- **Maximum Fee Rate**: 20% (2000 basis points)
- **Maximum String Length**: 64 characters
- **Maximum Decimal Precision**: 18 decimals

## Architecture

### Data Structures

#### Trading Venues
Stores information about registered exchanges including:
- Platform name
- Active status
- Fee rates
- Trading volume processed
- Last update block height

#### Market Pricing
Maintains real-time market data for token pairs:
- Exchange rates
- Available liquidity
- Token decimal precision
- Daily trading volume
- Last price update timestamp

#### Arbitrage Opportunities
Records detected profitable trades with:
- Buy and sell venue IDs
- Token pair information
- Price differences
- Net profit margins
- Maximum trade sizes
- Execution status

#### User Balances
Tracks token holdings for each user within the system

#### Transaction Records
Maintains history of executed trades including:
- Trader address
- Trade amounts
- Realized profits
- Gas costs
- Execution timestamps

## Core Functions

### Administrative Functions

#### register-venue
```clarity
(register-venue (platform-name (string-ascii 64)) (fee-bps uint))
```
Registers a new trading venue in the system. Only callable by contract deployer.

**Parameters:**
- `platform-name`: Name of the exchange (max 64 characters)
- `fee-bps`: Trading fee in basis points

**Returns:** Venue ID

#### set-venue-status
```clarity
(set-venue-status (venue-id uint) (active bool))
```
Enables or disables a trading venue.

#### update-market-data
```clarity
(update-market-data (venue-id uint) (token-a principal) (token-b principal) 
                     (rate uint) (liquidity uint) (decimals-a uint) (decimals-b uint))
```
Updates price and liquidity information for a token pair on a specific venue.

#### set-engine-status
```clarity
(set-engine-status (active bool))
```
Enables or disables the entire arbitrage engine.

#### emergency-shutdown
```clarity
(emergency-shutdown)
```
Immediately halts all trading operations.

### Trading Functions

#### detect-arbitrage
```clarity
(detect-arbitrage (buy-venue uint) (sell-venue uint) 
                  (base-token principal) (quote-token principal))
```
Scans for arbitrage opportunities between two venues for a given token pair. Creates a new opportunity record if the profit threshold is met.

**Returns:** Opportunity ID if viable, error otherwise

#### execute-arbitrage
```clarity
(execute-arbitrage (opportunity-id uint) (trade-amount uint))
```
Executes a detected arbitrage opportunity with the specified trade amount.

**Validations:**
- Engine must be active
- Opportunity must exist and not be executed
- Trade amount must be within limits
- Sufficient liquidity must be available

### Portfolio Management

#### deposit-tokens
```clarity
(deposit-tokens (token principal) (amount uint))
```
Deposits tokens into the user's trading portfolio.

#### withdraw-tokens
```clarity
(withdraw-tokens (token principal) (amount uint))
```
Withdraws tokens from the user's portfolio. Requires sufficient balance.

### Read-Only Functions

#### get-venue-info
```clarity
(get-venue-info (venue-id uint))
```
Retrieves information about a registered venue.

#### get-market-data
```clarity
(get-market-data (venue-id uint) (token-a principal) (token-b principal))
```
Retrieves current market data for a token pair on a venue.

#### get-opportunity-details
```clarity
(get-opportunity-details (opportunity-id uint))
```
Retrieves details of a detected arbitrage opportunity.

#### get-user-balance
```clarity
(get-user-balance (owner principal) (token principal))
```
Returns a user's token balance within the system.

#### get-system-stats
```clarity
(get-system-stats)
```
Returns comprehensive system statistics including:
- Engine status
- Total volume traded
- Total profits earned
- Gas price estimate
- Counter values
- Configuration parameters

#### calculate-arbitrage-profit
```clarity
(calculate-arbitrage-profit (buy-price uint) (sell-price uint) 
                            (volume uint) (buy-fee uint) (sell-fee uint))
```
Calculates the potential profit from an arbitrage trade after fees.

#### is-opportunity-viable
```clarity
(is-opportunity-viable (buy-price uint) (sell-price uint) 
                       (buy-fee uint) (sell-fee uint))
```
Validates whether an arbitrage opportunity meets the minimum profit threshold.

## Error Codes

- `u1001`: Unauthorized access
- `u1002`: Insufficient token balance
- `u1003`: Invalid trade amount
- `u1004`: Excessive price slippage
- `u1005`: Unprofitable arbitrage trade
- `u1006`: Trading venue not registered
- `u1007`: Token pair unavailable
- `u1008`: Trade execution failure
- `u1009`: Insufficient market liquidity
- `u1010`: Invalid trading venue identifier
- `u1011`: Invalid input parameters
- `u1012`: Invalid string length
- `u1013`: Invalid decimal precision

## Usage Workflow

1. **Setup Phase**
   - Deploy contract (deployer becomes owner)
   - Register trading venues using `register-venue`
   - Update market data for token pairs using `update-market-data`

2. **Trading Phase**
   - Users deposit tokens using `deposit-tokens`
   - System detects opportunities using `detect-arbitrage`
   - Users execute profitable trades using `execute-arbitrage`
   - Users withdraw profits using `withdraw-tokens`

3. **Monitoring**
   - Query system statistics with `get-system-stats`
   - Review transaction history with `get-transaction-record`
   - Check opportunity viability with `is-opportunity-viable`

## Security Features

- Access control: Critical functions restricted to contract deployer
- Input validation: Comprehensive validation of all parameters
- Balance checks: Ensures sufficient funds before trade execution
- Profitability validation: Only executes trades meeting minimum profit threshold
- Liquidity checks: Validates sufficient market depth
- Emergency controls: Immediate shutdown capability

## Limitations

- Requires manual market data updates by contract owner
- Does not interact with actual DEX contracts (simplified model)
- No automatic price feed integration
- Token transfers are tracked internally rather than using actual token contracts

## Best Practices

1. Always validate opportunities before execution
2. Monitor gas costs against potential profits
3. Set appropriate slippage tolerances
4. Regularly update market data for accuracy
5. Use read-only functions to preview calculations
6. Keep sufficient balances deposited for trading
7. Monitor system statistics for performance tracking