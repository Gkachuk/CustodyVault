# CustodyVault Smart Contract

## Overview
CustodyVault provides institutional-grade asset custody on Stacks using Clarity with multi-signature approval workflows and daily withdrawal limits. It ensures secure asset management with multiple layers of authorization.

## Features
- **Multi-Signature Approval**: Requires 2+ approvals for withdrawals
- **Daily Withdrawal Limits**: Configurable per-vault daily withdrawal caps (500M STX/day default)
- **Automatic Limit Reset**: Daily limits reset every 144 blocks (≈1 day)
- **Co-Signer Management**: Add and manage approved signatories with weights
- **Secure Asset Holding**: STX custody with transparent balance tracking
- **Emergency Controls**: Pausable functionality for security incidents
- **Withdrawal Requests**: Request/approve/execute workflow separation
- **Complete Audit Trail**: Events for all vault operations

## Security Features
- Role-Based Access Control (RBAC) with distinct responsibilities
- Multi-signature requirement (2-10 configurable signers)
- Daily withdrawal limits with automatic reset
- Safe STX transfer pattern with validation
- Pausable mechanism for emergency scenarios
- Vault balance validation
- Full state transition tracking
- Recipient address validation

## Contract Functions

### Vault Owner Functions
- `create-custody-vault(min-signatures)`: Create new custody vault
- `add-co-signatory(vault-id, signatory, weight)`: Add signer
- `approve-signatory(vault-id, signatory)`: Approve signer
- `deposit-assets(vault-id, amount)`: Add funds to vault
- `request-withdrawal(vault-id, recipient, amount, reason)`: Initiate withdrawal
- `execute-withdrawal(request-id)`: Execute approved withdrawal
- `lock-vault(vault-id)`: Emergency vault freeze

### Co-Signer Functions
- `sign-withdrawal(request-id, approved)`: Approve or reject withdrawal

### Admin Functions
- None (owner-controlled)

### Read-Only Functions
- `get-vault(vault-id)`: View vault details
- `get-vault-signatory(vault-id, signatory)`: View signer info
- `get-withdrawal-request(request-id)`: View request status
- `get-total-locked()`: Total locked assets
- `get-daily-withdrawal-amount(vault-id, day)`: Daily withdrawal tracking

## Testing Recommendations
- Test multi-signature approval workflow
- Verify daily withdrawal limit enforcement
- Test limit reset at day boundary
- Validate co-signer management
- Test vault freeze functionality
- Verify recipient address validation

## Deployment Checklist
- [ ] Configure vault owner
- [ ] Set up co-signer team (2+ members)
- [ ] Set daily withdrawal limit (default: 500M STX)
- [ ] Deploy on testnet
- [ ] Conduct security audit
- [ ] Test multi-sig flow

## License
MIT
