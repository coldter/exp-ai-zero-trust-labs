# Runbook: Break-Glass Emergency Access

## Trigger
- Critical service outage
- Normal authentication/authorization system is unavailable
- Time-sensitive diagnosis required

## Pre-Conditions
- [ ] Confirm normal access is genuinely unavailable (not just slow)
- [ ] Confirm this is a P1/P2 incident requiring immediate access
- [ ] Log who is activating break-glass and why

## Activation

1. **Activate break-glass credentials**
   ```bash
   make break-glass-activate
   ```

2. **Note the constraints**
   - Token TTL: 5 minutes
   - Max uses: 10
   - All actions are audit-logged

3. **Perform diagnosis**
   ```bash
   # Check service health
   curl http://localhost:8081/health

   # Check database connectivity
   docker exec ir-database pg_isready -U app

   # Check container logs
   docker logs ir-api-service --tail 50
   ```

## During Break-Glass

- [ ] Only access what is strictly necessary
- [ ] Document every action taken
- [ ] Do not modify production data unless absolutely required
- [ ] Stay within the 5-minute window

## Deactivation

4. **Deactivate as soon as possible**
   ```bash
   make break-glass-deactivate
   ```

5. **Verify token was revoked**
   ```bash
   # Attempting to use the old token should fail
   ```

## Post Break-Glass

6. **Review the audit trail**
   ```bash
   docker exec ir-vault cat /vault/logs/audit.log | tail -20
   ```

7. **Document the incident**
   - Why was break-glass needed?
   - What actions were taken?
   - Was the scope of access appropriate?

8. **Regenerate break-glass credentials**
   - The used token is revoked; ensure a fresh one is provisioned
