# KeepTang security documents

Results of the internal security review of December 2026. This is an internal
review, not a certification: KeepTang does not hold ISO 27001, PDPA or OWASP
certification, and nothing here should be read as claiming one.

Status words used across these files:

| Word | Meaning |
| --- | --- |
| **PASS** | Tested, with the evidence named next to it. |
| **FIXED (not deployed)** | Fixed in this repository and tested locally, but not yet live in production. |
| **OPEN** | Known and not fixed. |
| **NOT VERIFIED** | Not tested. Never counted as a pass. |
| **ACCEPTED** | Known, judged low enough to leave, with the reason written down. |

| File | What it holds |
| --- | --- |
| [SECURITY_AUDIT_REPORT.md](SECURITY_AUDIT_REPORT.md) | Summary of the review and its findings |
| [SECURITY_ARCHITECTURE.md](SECURITY_ARCHITECTURE.md) | How the app, Firebase and the rules fit together |
| [DATA_FLOW_DIAGRAM.md](DATA_FLOW_DIAGRAM.md) | Where each kind of data goes |
| [THREAT_MODEL.md](THREAT_MODEL.md) | Attackers, assets and threats (STRIDE) |
| [ACCESS_CONTROL_MATRIX.md](ACCESS_CONTROL_MATRIX.md) | Who may do what to each path |
| [VULNERABILITY_REGISTER.md](VULNERABILITY_REGISTER.md) | Every finding and its status |
| [SECURITY_TEST_REPORT.md](SECURITY_TEST_REPORT.md) | Tests run, how, and their results |
| [SECURITY_ACCEPTANCE_CRITERIA.md](SECURITY_ACCEPTANCE_CRITERIA.md) | What must be true before a release |
| [THIRD_PARTY_DEPENDENCY_AUDIT.md](THIRD_PARTY_DEPENDENCY_AUDIT.md) | Packages and their known issues |
| [PDPA_COMPLIANCE.md](PDPA_COMPLIANCE.md) | Personal data handling against Thailand's PDPA |
| [SECURITY_POLICY.md](SECURITY_POLICY.md) | Reporting a vulnerability; rules for contributors |
| [INCIDENT_RESPONSE_PLAN.md](INCIDENT_RESPONSE_PLAN.md) | What to do when something goes wrong, and the incident log |
| [DISASTER_RECOVERY_PLAN.md](DISASTER_RECOVERY_PLAN.md) | Getting data back |
| [SECURITY_CHANGELOG.md](SECURITY_CHANGELOG.md) | Security changes by date |
| [ROLLOUT_PLAN.md](ROLLOUT_PLAN.md) | The order to ship the guest-ownership change in, and how to roll back |

The release checklist is [SECURITY_CHECKLIST.md](../../SECURITY_CHECKLIST.md) at the repository root.
