# Runbook: Compromised Account Response

## Trigger
- Alert: High request rate from service account
- Alert: Endpoint enumeration detected
- Alert: Service account accessing unexpected resources

## Severity Assessment
- [ ] What type of account is compromised? (user / service / admin)
- [ ] What is the account's permission level?
- [ ] Is the account still actively being used by the attacker?

## Immediate Actions (< 5 minutes)

1. **Identify the account**
   ```bash
   # Check active sessions
   ./scripts/contain.sh show-sessions
   ```

2. **Revoke all sessions for the account**
   ```bash
   ./scripts/contain.sh revoke-user <username>
   ```

3. **Verify containment**
   ```bash
   # The compromised token should no longer work
   curl -H "Authorization: Bearer <stolen-token>" http://localhost:8081/api/me
   # Should return 401
   ```

## Investigation (< 30 minutes)

4. **Reconstruct timeline**
   ```bash
   make reconstruct-timeline
   ```

5. **Determine blast radius**
   - What endpoints were accessed?
   - What data was potentially exposed?
   - Were any privilege escalation attempts made?

6. **Identify root cause**
   - How was the account compromised?
   - Was it credential theft, brute force, or token replay?

## Recovery

7. **Rotate credentials**
   - [ ] Reset the account password
   - [ ] Regenerate any API keys
   - [ ] Rotate related secrets in Vault

8. **Monitor for re-compromise**
   - Watch for the same account or IP in logs
   - Set up enhanced alerting for 72 hours

## Post-Incident

9. **Generate post-mortem**
   ```bash
   make generate-postmortem
   ```
10. **Document lessons learned**
11. **Update detection rules if needed**
