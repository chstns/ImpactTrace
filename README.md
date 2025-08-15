# ImpactTrace

A blockchain-powered philanthropy platform that ensures transparent donation tracking, community-governed fund allocation, and verifiable impact for charitable causes — minimizing overhead and guaranteeing funds reach intended beneficiaries on-chain.

---

## Overview

ImpactTrace leverages four main smart contracts to create a decentralized, accountable ecosystem for donors, charities, and beneficiaries:

1. **Donation Pool Contract** – Manages incoming donations and pools funds for specific causes.
2. **Governance DAO Contract** – Enables community voting on fund allocation proposals.
3. **Impact Verification Contract** – Verifies project milestones via oracles and automates fund releases.
4. **Transparency Treasury Contract** – Tracks all transactions and distributes rewards for verified contributions.

---

## Features

- **Transparent donation pooling** with real-time tracking  
- **DAO-based governance** for donor and stakeholder decision-making  
- **Milestone-based fund releases** ensured by oracle-verified impact  
- **Automated treasury management** with low-overhead distributions  
- **Reward mechanisms** for verifiers and active participants  
- **Immutable audit trails** for all fund movements and outcomes  

---

## Smart Contracts

### Donation Pool Contract
- Accept donations in native tokens or stablecoins
- Pool funds into cause-specific buckets with metadata (e.g., project descriptions)
- Emit events for donation receipts and pool balances

### Governance DAO Contract
- Proposal creation for fund allocations or project approvals
- Token-weighted voting by donors and stakeholders
- Quorum enforcement and automated execution of passed proposals

### Impact Verification Contract
- Integrate with off-chain oracles for milestone proofs (e.g., photos, reports, or IoT data)
- Conditional fund releases upon verification
- Dispute resolution mechanisms for failed verifications

### Transparency Treasury Contract
- Route funds from pools to beneficiaries or verifiers
- Track and log all inflows/outflows with timestamps
- Distribute small rewards to verifiers or referrers from a dedicated fee pool

---

## Installation

1. Install [Clarinet CLI](https://docs.hiro.so/clarinet/getting-started)
2. Clone this repository:
   ```bash
   git clone https://github.com/yourusername/impacttrace.git
   ```
3. Run tests:
    ```bash
    npm test
    ```
4. Deploy contracts:
    ```bash
    clarinet deploy
    ```

## Usage

Each smart contract operates independently but integrates with others for a complete philanthropy workflow.
Refer to individual contract documentation for function calls, parameters, and usage examples.

## License

MIT License