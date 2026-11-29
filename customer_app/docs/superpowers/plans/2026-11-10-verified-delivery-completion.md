# Step 7E local delivery completion plan

Owner-authorized local database work only; preserve 011-018 and all old containers.
1. Start a new network-none PostgreSQL 17 container and checkpoint source hashes.
2. Verify missing completion contracts with a negative-first test.
3. Proposal 019: customer-only one-time delivery code (bcrypt, 5 minute expiry, 5 attempts per code/20 per order, 30-second issuance cooldown), independent immutable customer cash-tender attestation, rider exact-amount confirmation, immutable COD receipt, atomic Delivered/assignment release, auditable exception requests without automatic resolution.
4. Enforce order -> rider -> assignment -> ledger -> credential/proof locks; successful request UUID retries return the original receipt. Never send secrets to outbox/logs; no real customer identities.
5. Run focused role/ownership/proof/replay/failure tests and genuinely overlapping transactions, then prior 011-018/Cart/Address/Checkout regression suites.
6. Report exact checks, known 7D blockers, isolation and source preservation. No hosted or UI integration, no cash handling, no staging/commit/push.
