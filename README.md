# Barangay Water System

Salesforce metadata for digitizing resident water-service records in the authorized Developer Org `barangay-water-dev`.

**Developer:** [kathlyn-hq](https://github.com/kathlyn-hq)

Commit labels: `CG:` identifies Codex/ChatGPT-assisted changes; `CL:` identifies Claude-assisted changes.

## MVP data model

- Resident (the staff-facing source of truth)
- Water Connection
- Meter Reading
- Billing
- Payment with billing verification
- Service Request
- Document Record (with Salesforce Files attached to each record)

Each Resident automatically receives a hidden household Account and Contact. Those
standard records exist only as the identity bridge required for a future authenticated
Experience Cloud resident login; staff work with `Resident__c` instead of Contact.

The portal supports separate permission-set groups for Billing, Meter Reading,
Service Desk, Records, and Administration. GCash, PayMaya, and QR Code are currently
submission methods: residents enter a transaction reference and Billing verifies it.
A merchant payment gateway is not included.

Org-specific site and network metadata that contains administrator or sender email
addresses is intentionally excluded from the public repository.

Only fictional test data should be used in the Developer Org. Production resident data requires a separately reviewed security, privacy, backup, and access-control plan.
