# Step 7D local execution plan

Owner authorizes local implementation/testing; no hosted or Flutter actions.
1. Preserve source hashes and old Docker state; start one new network-none test container.
2. Add a failing pickup-contract test and a spoofed scheduler-flag regression.
3. Proposal 018: private 5-minute seller acknowledgment, rider receipt RPC, immutable pickup audit, one primary Out for Delivery event, no payment/inventory mutation.
4. Split the scheduler-only dispatch engine from the authenticated staff guard; replace only the 017 fallback calls and public text-ID adapter. Document outbox recovery/at-least-once limitations and current Wave 2 exclusions.
5. Run exact prior SQL suites, new authorization/integrity tests and genuine blocking races in fresh synthetic case databases.
6. Record final counts, limitations, hashes and handoff; retain containers; no deployment or next step.
