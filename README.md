# SupervisorRank

A decentralized reputation system for content supervisors built on the Stacks blockchain. SupervisorRank measures oversight effectiveness, bias metrics, and appeal rates through community-validated scoring oracles, providing transparent and accountable content moderation tracking.

## Overview

SupervisorRank is a Clarity smart contract that creates an immutable record of content moderation decisions, appeals, and supervisor performance. It leverages a decentralized oracle network to validate supervisor scores, ensuring fair and transparent reputation tracking for content moderators across platforms.

## Features

- **Supervisor Registration**: Decentralized registration system for content moderators
- **Decision Tracking**: Immutable records of all moderation decisions with timestamps and reasoning
- **Appeal System**: Transparent appeal process with outcome tracking and resolution
- **Performance Metrics**: Automated calculation of appeal rates, overturn rates, and decision statistics
- **Oracle-Based Scoring**: Community-validated effectiveness and bias scores through decentralized oracles
- **Weighted Validation**: Oracle submissions weighted by reputation for accurate score aggregation
- **Reputation Analytics**: Comprehensive metrics including bias scores, effectiveness ratings, and historical performance
- **Access Control**: Role-based permissions for supervisors, oracles, and contract administrators

## Technical Specifications

**Blockchain**: Stacks
**Language**: Clarity
**Clarity Version**: 3
**Contract Version**: 1.0.0

### Key Metrics Tracked

- Total decisions made by each supervisor
- Upheld vs. overturned decisions
- Appeal rates (appeals per total decisions)
- Overturn rates (successful appeals per total appeals)
- Bias scores (0-100, lower is better)
- Effectiveness scores (0-100, higher is better)

### Oracle Requirements

- Minimum 3 oracle validations required for score finalization
- Validation weights based on oracle reputation (1-10x multiplier)
- Aggregate scoring with weighted averages

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development tool
- [Node.js](https://nodejs.org/) (v14 or higher)
- [Stacks Wallet](https://www.hiro.so/wallet) for deployment

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd SupervisorRank
```

2. Navigate to the contract directory:
```bash
cd SupervisorRank_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify contract integrity:
```bash
clarinet check
```

5. Run tests:
```bash
clarinet test
```

## Usage Examples

### Register as a Supervisor

```clarity
(contract-call? .SupervisorRank register-supervisor)
```

Returns: `(ok <supervisor-id>)`

### Record a Moderation Decision

```clarity
(contract-call? .SupervisorRank record-decision
    "content-abc123"
    "rejected"
    "Violates community guidelines section 4.2")
```

Parameters:
- `content-id`: Unique identifier for the content (string-ascii 64)
- `decision-type`: "approved", "rejected", or "flagged"
- `reason`: Explanation for the decision (string-ascii 256)

Returns: `(ok <decision-id>)`

### File an Appeal

```clarity
(contract-call? .SupervisorRank file-appeal
    u1
    "Decision appears biased, content follows guidelines")
```

Parameters:
- `decision-id`: ID of the decision being appealed
- `reason`: Justification for the appeal (string-ascii 256)

Returns: `(ok <appeal-id>)`

### Resolve an Appeal

```clarity
(contract-call? .SupervisorRank resolve-appeal
    u1
    "overturned"
    u5)
```

Parameters:
- `appeal-id`: ID of the appeal to resolve
- `outcome`: "upheld" or "overturned"
- `reviewer-id`: Supervisor ID of the reviewer

Returns: `(ok true)`

### Register as an Oracle

```clarity
(contract-call? .SupervisorRank register-oracle)
```

Returns: `(ok true)`

### Submit Oracle Validation

```clarity
(contract-call? .SupervisorRank submit-oracle-validation
    u1
    u75
    u30)
```

Parameters:
- `supervisor-id`: ID of the supervisor being evaluated
- `effectiveness-score`: Score from 0-100 (higher is better)
- `bias-score`: Score from 0-100 (lower is better)

Returns: `(ok true)`

### Finalize Supervisor Scores

```clarity
(contract-call? .SupervisorRank finalize-supervisor-scores u1)
```

Requires at least 3 oracle validations. Returns weighted average scores:

```clarity
(ok { effectiveness: u72, bias: u28 })
```

### Query Supervisor Metrics

```clarity
(contract-call? .SupervisorRank get-supervisor-metrics u1)
```

Returns comprehensive metrics:

```clarity
(ok {
    supervisor-id: u1,
    total-decisions: u150,
    upheld-decisions: u135,
    overturned-decisions: u15,
    appeal-rate: u20,
    overturn-rate: u10,
    bias-score: u28,
    effectiveness-score: u72,
    active: true
})
```

## Contract Functions Documentation

### Public Functions

#### `register-supervisor()`
Registers the caller as a new supervisor with initial neutral scores (50/100).

**Access**: Public
**Returns**: `(ok uint)` with supervisor ID

#### `record-decision(content-id, decision-type, reason)`
Records a moderation decision by an active supervisor.

**Access**: Active supervisors only
**Returns**: `(ok uint)` with decision ID

#### `file-appeal(decision-id, reason)`
Files an appeal against a moderation decision.

**Access**: Public
**Returns**: `(ok uint)` with appeal ID

#### `resolve-appeal(appeal-id, outcome, reviewer-id)`
Resolves a pending appeal with an outcome.

**Access**: Contract owner or authorized supervisor
**Returns**: `(ok bool)`

#### `register-oracle()`
Registers the caller as an oracle validator with initial 50/100 reputation.

**Access**: Public
**Returns**: `(ok bool)`

#### `submit-oracle-validation(supervisor-id, effectiveness-score, bias-score)`
Submits oracle validation scores for a supervisor.

**Access**: Active oracles only
**Constraints**: Scores must be 0-100
**Returns**: `(ok bool)`

#### `finalize-supervisor-scores(supervisor-id)`
Calculates and applies final scores based on oracle validations.

**Access**: Public
**Requirements**: Minimum 3 oracle validations
**Returns**: `(ok { effectiveness: uint, bias: uint })`

#### `deactivate-supervisor(supervisor-id)`
Deactivates a supervisor account.

**Access**: Contract owner only
**Returns**: `(ok bool)`

### Read-Only Functions

#### `get-supervisor(supervisor-id)`
Retrieves complete supervisor data including all metrics.

#### `get-supervisor-id-by-address(address)`
Looks up supervisor ID by their principal address.

#### `get-decision(decision-id)`
Retrieves decision details including content ID, type, and status.

#### `get-appeal(appeal-id)`
Retrieves appeal information including outcome and resolution data.

#### `get-oracle(oracle-address)`
Retrieves oracle validator data and reputation.

#### `get-validation-aggregate(supervisor-id)`
Retrieves aggregated oracle validation data for a supervisor.

#### `get-appeal-rate(supervisor-id)`
Calculates appeal rate as percentage (appeals / total decisions * 100).

#### `get-overturn-rate(supervisor-id)`
Calculates overturn rate as percentage (overturned / total appeals * 100).

#### `get-supervisor-metrics(supervisor-id)`
Returns comprehensive metrics including all performance indicators.

## Deployment Guide

### Deploy to Testnet

1. Configure your testnet settings in `settings/Testnet.toml`

2. Deploy the contract:
```bash
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/testnet.yaml
```

3. Verify deployment:
```bash
clarinet deployments status --testnet
```

### Deploy to Mainnet

1. Review and configure mainnet settings in `settings/Mainnet.toml`

2. Ensure thorough testing on testnet before mainnet deployment

3. Generate mainnet deployment plan:
```bash
clarinet deployments generate --mainnet
```

4. Review the deployment plan carefully

5. Deploy to mainnet:
```bash
clarinet deployments apply -p deployments/mainnet.yaml
```

6. Verify contract deployment on Stacks Explorer

### Post-Deployment

1. Record the contract principal address
2. Verify contract functions using Clarinet console
3. Test with small transactions before production use
4. Set up monitoring for contract events

## Security Notes

### Access Control

- **Contract Owner**: Has exclusive rights to deactivate supervisors
- **Supervisors**: Can only record decisions when active status is true
- **Oracles**: Must be registered and active to submit validations
- **Appeal Reviewers**: Must be contract owner or authorized supervisor

### Data Integrity

- All decisions are immutable once recorded
- Appeals can only be filed once per decision
- Scores require minimum oracle validations before finalization
- Supervisor IDs are sequential and non-reusable

### Best Practices

1. **Oracle Diversity**: Encourage diverse oracle participation to prevent collusion
2. **Regular Audits**: Review supervisor metrics periodically for anomalies
3. **Appeal Monitoring**: Track appeal rates to identify problematic supervisors
4. **Oracle Reputation**: Monitor oracle validation patterns for accuracy
5. **Score Finalization**: Only finalize scores after sufficient validation period

### Known Limitations

- Oracle validations can be submitted multiple times by the same oracle (overwrites previous)
- No built-in dispute mechanism for oracle submissions
- Score finalization is irreversible once applied
- Contract owner has privileged deactivation rights

### Audit Recommendations

Before production deployment, consider:
- Third-party smart contract security audit
- Gas optimization analysis for high-volume operations
- Oracle manipulation scenario testing
- Edge case handling verification
- Stress testing with concurrent transactions

## Error Codes

- `u100` - Owner-only operation attempted by non-owner
- `u101` - Resource not found (supervisor, decision, appeal)
- `u102` - Resource already exists (duplicate registration)
- `u103` - Unauthorized access attempt
- `u104` - Invalid score value (must be 0-100)
- `u105` - Invalid or inactive oracle
- `u106` - Insufficient oracle validations (minimum 3 required)

## License

This project is provided as-is for transparency and accountability in content moderation systems.

## Contributing

Contributions are welcome. Please ensure:
- All tests pass before submitting pull requests
- Code follows Clarity best practices
- Documentation is updated for new features
- Security implications are considered and documented

## Support

For issues, questions, or feature requests, please open an issue in the repository.
