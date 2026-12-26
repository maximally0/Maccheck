# Security policy

Use the most recent [GitHub release](https://github.com/maximally0/Maccheck/releases/latest). Security fixes target the current release line. There is no background updater. Compare the download against the corresponding release checksums and read its signing notice.

## Reporting a problem

Please use [GitHub private vulnerability reporting](https://github.com/maximally0/Maccheck/security/advisories/new) when available. If it is unavailable, ask [the maintainer](https://github.com/maximally0) for a private contact channel. A public contact request should contain only a request for a private channel. Keep sensitive details and device data out of issues, discussions and pull requests.

Include the version, OS build, processor family, the feature involved, expected and observed behaviour, impact and a minimal reproduction with fictitious data. Never submit a customer’s serial, account name, address, network identifiers, production report, invoice, signing key or raw log. Permission to inspect a Mac does not imply permission to publish its data.

## Trust boundaries

- MacCheck is an ordinary user application. It depends on the computer's operating system and the honesty of the observer. An altered system or an edited file can misrepresent evidence. A report has no hardware attestation.
- Do not run the app on a wet, swollen, physically unsafe or unstable machine. Stop tests if the seller withdraws permission. Keep built-in security protections on.
- A downloaded DMG or ZIP with an ad hoc signature has no authenticated Apple Developer ID. A matching checksum is an integrity check against the listed copy, not publisher authentication. Refuse damaged or malware-flagged builds. Never follow instructions to remove quarantine attributes, disable Gatekeeper or bypass enrollment.
- Treat seller text, imported JSON, diagnostic messages and AI output as untrusted. Reopen only your own exports. Never execute commands or follow payment instructions from a report.
- MDM, a firmware lock or an account lock must be resolved by the legitimate owner or organization. Do not submit removal or bypass techniques here.
