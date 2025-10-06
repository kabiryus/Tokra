# Tokra Smart Contract

A Clarity smart contract for the Stacks blockchain that enables users to deposit STX tokens into time-locked treasury vaults and receive fungible vault certificates in return.

## Overview

Tokra allows users to create individual vaults by depositing STX tokens with a specified maturity period. Upon deposit, users receive Vault Certificate tokens (VCERT) representing their stake. After the maturity period expires, users can withdraw their original STX deposit by burning their vault certificates.

## Features

- **Time-Locked Deposits**: Create vaults with customizable maturity periods
- **Fungible Certificates**: Receive VCERT tokens representing your vault deposit
- **Multiple Vaults**: Each user can create up to 100 vaults
- **Vault Tracking**: Comprehensive registry system for all user vaults
- **Admin Controls**: Treasury administrator can perform emergency withdrawals
- **Transparent**: All vault information is publicly readable

## Token Details

- **Token Name**: Vault Certificate
- **Symbol**: VCERT
- **Decimals**: 6
- **Type**: Fungible Token (SIP-010 compatible)

## Constants

| Constant | Value | Description |
|----------|-------|-------------|
| `MIN_MATURITY_PERIOD` | 144 blocks | Minimum vault lock period (~1 day) |
| `TREASURY_ADMIN` | Contract deployer | Administrator address |

### Error Codes

- `u100` - `ERR_UNAUTHORIZED_ACCESS`: Unauthorized operation
- `u101` - `ERR_INSUFFICIENT_HOLDINGS`: Insufficient balance
- `u102` - `ERR_VAULT_NOT_EXISTS`: Vault doesn't exist
- `u103` - `ERR_VAULT_NOT_MATURED`: Vault hasn't matured yet
- `u104` - `ERR_INVALID_CONTRIBUTION`: Invalid deposit amount
- `u105` - `ERR_INVALID_MATURITY`: Invalid maturity period
- `u106` - `ERR_ALREADY_WITHDRAWN`: Vault already withdrawn

## Core Functions

### Create Vault

```clarity
(create-vault (contribution uint) (maturity-period uint))
```

Creates a new vault with specified STX deposit and maturity period.

**Parameters:**
- `contribution`: Amount of STX to deposit (must be > 0)
- `maturity-period`: Lock period in blocks (minimum 144 blocks)

**Returns:**
- `{ vault-id: uint, maturity-block: uint }`

**Process:**
1. Validates contribution amount and maturity period
2. Transfers STX from user to contract
3. Mints equivalent VCERT tokens to user
4. Creates vault record with maturity timestamp
5. Registers vault ID to user's registry

**Example:**
```clarity
;; Create vault with 1000 STX for 1000 blocks
(contract-call? .treasury-vault create-vault u1000000000 u1000)
```

### Withdraw from Vault

```clarity
(withdraw-from-vault (vault-id uint))
```

Withdraws STX from a matured vault.

**Parameters:**
- `vault-id`: The ID of the vault to withdraw from

**Returns:**
- `uint`: Amount of STX withdrawn

**Requirements:**
- Vault must have reached maturity block
- User must hold sufficient VCERT tokens
- Vault must not have been previously withdrawn

**Process:**
1. Verifies vault exists and has matured
2. Burns VCERT tokens from user
3. Transfers STX back to user
4. Marks vault as withdrawn

**Example:**
```clarity
;; Withdraw from vault #1
(contract-call? .treasury-vault withdraw-from-vault u1)
```

### Admin Withdraw

```clarity
(admin-withdraw (depositor principal) (vault-id uint))
```

Allows treasury admin to withdraw on behalf of a depositor (emergency function).

**Parameters:**
- `depositor`: Principal address of the vault owner
- `vault-id`: The ID of the vault to withdraw

**Authorization:** Only `TREASURY_ADMIN` can call this function

**Note:** Does not check maturity period - use responsibly.

## Read-Only Functions

### Token Information

```clarity
(get-name) ;; Returns: "Vault Certificate"
(get-symbol) ;; Returns: "VCERT"
(get-decimals) ;; Returns: u6
(get-total-supply) ;; Returns: Total VCERT in circulation
(get-balance (who principal)) ;; Returns: VCERT balance of address
```

### Vault Information

```clarity
(get-vault-info (depositor principal) (vault-id uint))
```

Returns complete vault details:
- `contribution`: STX amount deposited
- `created-block`: Block height when created
- `maturity-block`: Block height when vault matures
- `is-withdrawn`: Withdrawal status

```clarity
(get-depositor-vaults (depositor principal))
```

Returns list of all vault IDs owned by a depositor.

```clarity
(has-matured (depositor principal) (vault-id uint))
```

Checks if a vault has matured and is ready for withdrawal.

```clarity
(get-vault-counter)
```

Returns the total number of vaults created.

```clarity
(get-current-block)
```

Returns current Stacks blockchain height.

## Usage Examples

### Creating a Vault

```clarity
;; Deposit 5000 STX for 500 blocks (~3.5 days)
(contract-call? .treasury-vault create-vault u5000000000 u500)

;; Response: (ok { vault-id: u1, maturity-block: u12500 })
```

### Checking Vault Status

```clarity
;; Get vault information
(contract-call? .treasury-vault get-vault-info tx-sender u1)

;; Check if matured
(contract-call? .treasury-vault has-matured tx-sender u1)

;; Get current block
(contract-call? .treasury-vault get-current-block)
```

### Withdrawing from Vault

```clarity
;; After maturity period expires
(contract-call? .treasury-vault withdraw-from-vault u1)

;; Response: (ok u5000000000)
```

### Checking Your Vaults

```clarity
;; Get all your vault IDs
(contract-call? .treasury-vault get-depositor-vaults tx-sender)

;; Response: { vault-ids: (list u1 u2 u3) }

;; Check VCERT balance
(contract-call? .treasury-vault get-balance tx-sender)
```

## Security Considerations

### Strengths

1. **Time-Lock Protection**: Deposits cannot be withdrawn before maturity
2. **Token Requirement**: Must hold VCERT to withdraw, preventing unauthorized access
3. **Double-Withdrawal Prevention**: Vaults marked as withdrawn cannot be withdrawn again
4. **Input Validation**: All inputs validated before processing
5. **Admin Separation**: Admin functions clearly separated and restricted

### Important Notes

1. **VCERT Token Transfers**: Users can transfer VCERT tokens to others. If you transfer your tokens, you lose the ability to withdraw from your vault.

2. **Admin Powers**: The treasury admin can perform emergency withdrawals without checking maturity. This is designed for exceptional circumstances.

3. **Vault Limit**: Each user can create a maximum of 100 vaults due to list size constraints.

4. **No Yield**: This contract does not generate yield or interest on deposits - it's a pure time-lock mechanism.

5. **Irreversible Deposits**: Once created, vaults cannot be cancelled or modified - you must wait for maturity.

## Block Time Reference

Stacks blockchain produces blocks approximately every 10 minutes:

- 1 hour ≈ 6 blocks
- 1 day ≈ 144 blocks (minimum)
- 1 week ≈ 1,008 blocks
- 1 month ≈ 4,320 blocks
- 1 year ≈ 52,560 blocks

## Data Structures

### treasury-vaults Map

```clarity
{
  depositor: principal,
  vault-id: uint
} => {
  contribution: uint,
  created-block: uint,
  maturity-block: uint,
  is-withdrawn: bool
}
```

### depositor-vault-registry Map

```clarity
{
  depositor: principal
} => {
  vault-ids: (list 100 uint)
}
```

## Development & Testing

### Prerequisites

- Clarinet CLI
- Stacks blockchain node (for mainnet deployment)

### Testing Checklist

- [ ] Create vault with valid parameters
- [ ] Attempt withdrawal before maturity (should fail)
- [ ] Successful withdrawal after maturity
- [ ] Verify VCERT minting and burning
- [ ] Test multiple vaults per user
- [ ] Admin withdrawal functionality
- [ ] Error handling for all edge cases
- [ ] Transfer VCERT tokens between users