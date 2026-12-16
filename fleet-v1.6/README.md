# Fleet v1.6 — controlled Veyon 4.11.6 migration

[English](README.md) · [Read-only audit example](Audit-VeyonFleet.ReadOnly.ps1)

## Production case (December 2026)

In the original environment, 82 domain-joined Windows workstations migrated from Veyon 4.11.3/4.11.4 to pinned Veyon 4.11.6 using a reboot-aware GPO Computer Startup PowerShell workflow. The final machine was verified on 16 December 2026. **82/82 is a cumulative historical verification count**, not a simultaneous live audit. An unsupported 32-bit host was excluded from this denominator.

This folder contains a **new, anonymized read-only audit example**, not the production Startup Script, pinned installer package, private GPO, or exact deployment state-machine implementation. These should not be treated as an immediately executable mass-upgrade package.

### State machine

```text
New / NotStarted
       |
AwaitingReboot1 -- (approved boot) --> AwaitingReboot2
                                        |
                                   (approved boot)
                                        |
                                  ReadyToUpgrade
                                        |
                                      Success
```

If no active Interception driver/filter is present, New can advance to ReadyToUpgrade and Success on the same boot. ReadyToUpgrade is a transient checkpoint, not always a separate reboot.

The operational workflow pinned SHA256 hashes, checked the installer signature, configuration, Veyon service, TCP/11100 firewall scope, and performed migration as SYSTEM. It **never automatically rebooted workstations**, never intentionally deleted class UpperFilters wholesale, and excluded Windows Server/DC and unsupported 32-bit systems.

### Audit semantics

- **Verified**: current state is Success, version 4.11.6, VeyonService Running, correct class filters, Interception services Stopped **or** NotInstalled.
- **NeedsReview**: host is reachable but one or more checks fail.
- **UnreachableOrError**: endpoint could not be reliably audited; historical Verified must not be replaced with a claim of current failure or success.
- A successful enumeration with no driver means **NotInstalled** (Windows SC error 1060); a CIM error does **not** mean that the driver is absent.

### Running the public example

```powershell
.\Audit-VeyonFleet.ReadOnly.ps1 -ComputerName @('PC-LAB-01','PC-LAB-02') |
    Format-Table -AutoSize
```

This example only reads WMI/CIM, the standard Veyon installation location and the Fleet state file. It does not modify Group Policy, Windows services, the registry or driver files, and does not reboot. It requires appropriate administrator permissions, WMI/DCOM and SMB/C$ access.

Read the full [English article](https://notes.shandrov.ru/notes/windows/veyon-fleet-v16-controlled-migration/) or [Russian article](https://notes.shandrov.ru/ru/notes/windows/veyon-fleet-v16-controlled-migration/).

### Limits

Only example placeholders and Windows-standard registry class GUIDs are included. No real hostnames, AD identities, IP ranges, corporate package SHA256, tokens, or SYSVOL/NETLOGON URLs. Static review only: validate against a test VM before use.

**Sample output semantics:** `SampleAudit=ChecksPassed` means only the predicates present in this standalone example passed. It is **not** interchangeable with production Fleet `Verified`: the example does not verify every application configuration and firewall predicate. Set `-StateRelativePath 'ExampleOrg\Veyon\Fleet-v1\state.json'` to the correct authorized non-sensitive relative path in your environment; `ExampleOrg` is a placeholder. Never publish the production path.
