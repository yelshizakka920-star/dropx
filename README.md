
## Overview

DropX is a decentralized delivery bounty system built on the Stacks blockchain using Clarity smart contracts. The platform enables senders to create delivery bounties, couriers to claim and complete deliveries, and provides a trustless verification and payment mechanism for successful deliveries.

## Core Features

### 1. Delivery Bounty Creation
- Senders can create delivery bounties with specific details
- Each bounty includes pickup/dropoff locations, item description, and reward amount
- Bounties are locked with STX tokens as collateral

### 2. Courier Management
- Couriers can register on the platform
- Claim available delivery bounties
- Submit proof of delivery completion

### 3. Verification & Payment System
- Automated verification of delivery completion
- Dispute resolution mechanism
- Automatic payment release upon successful delivery
- Collateral return to senders after completion

### 4. Reputation System
- Track courier delivery statistics
- Track sender reliability
- Build trust within the ecosystem

## Smart Contract Architecture

### Main Data Structures

- **Deliveries**: Core delivery bounty records
- **Couriers**: Registered courier profiles
- **Delivery Stats**: Performance metrics for couriers
- **Disputes**: Dispute resolution records

### Key Functions

- `create-delivery`: Create new delivery bounty
- `register-courier`: Register as a courier
- `claim-delivery`: Claim an available delivery
- `complete-delivery`: Mark delivery as completed
- `verify-delivery`: Verify and release payment
- `raise-dispute`: Initiate dispute resolution
- `cancel-delivery`: Cancel unclaimed delivery

## Usage

### For Senders

1. Create a delivery bounty with details and reward amount
2. Wait for a courier to claim the delivery
3. Verify delivery completion
4. Payment automatically released to courier

### For Couriers

1. Register as a courier on the platform
2. Browse and claim available deliveries
3. Complete the delivery
4. Submit proof of completion
5. Receive payment upon verification

## Configuration

The contract includes configurable parameters:
- Minimum bounty amount
- Maximum dispute period
- Platform fee percentage
- Verification timeout periods

## Security Features

- STX token escrow for delivery bounties
- Time-locked operations
- Multi-stage verification process
- Dispute resolution mechanism
- Ownership verification for all operations

## Development

Built with:
- Clarity smart contract language
- Clarinet development framework
- Stacks blockchain

## Testing

Run tests with:
```bash
clarinet check
clarinet test
```

## License

MIT License
