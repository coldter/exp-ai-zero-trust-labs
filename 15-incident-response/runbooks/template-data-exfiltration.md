# Runbook: Data Exfiltration Response

## Trigger
- Alert: Unusual bulk data queries
- Alert: User accessing resources outside normal pattern
- Alert: High-sensitivity data access by unexpected user

## Severity Assessment
- [ ] What data is being accessed? (PII, financial, secrets)
- [ ] How long has the exfiltration been ongoing?
- [ ] Is it an insider or compromised external account?

## Immediate Actions (< 5 minutes)

1. **Identify the account**
   ```bash
   ./scripts/contain.sh show-sessions
   # Check Grafana: Sensitive Data Access panel
   ```

2. **Revoke the account immediately**
   ```bash
   ./scripts/contain.sh revoke-user <username>
   ```

3. **Verify containment**
   ```bash
   # Confirm the account can no longer access data
   ```

## Evidence Preservation (< 15 minutes)

4. **Export relevant logs before they rotate**
   ```bash
   make reconstruct-timeline > evidence-$(date +%Y%m%d).txt
   ```

5. **Document what was accessed**
   - Which endpoints were queried?
   - How many records were returned?
   - Were any bulk exports successful?
   - What sensitivity level was the data?

## Investigation

6. **Determine scope**
   - Total records potentially accessed
   - Time window of exfiltration
   - Were any access-denied attempts logged? (indicates intent beyond current permissions)

7. **Determine method**
   - Compromised credentials vs insider threat
   - Was MFA bypassed?
   - Were there prior reconnaissance activities?

## Recovery

8. **Assess notification requirements**
   - Does data exposure trigger breach notification?
   - Which data subjects are affected?

9. **Harden access controls**
   - [ ] Reduce token TTL for affected account type
   - [ ] Add rate limiting on bulk data endpoints
   - [ ] Add anomaly detection for data access patterns

## Post-Incident

10. **Generate post-mortem**
    ```bash
    make generate-postmortem
    ```
11. **Calculate actual vs potential blast radius**
12. **Update detection thresholds**
