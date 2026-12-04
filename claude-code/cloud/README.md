# claude-code/cloud

Claude Code cloud environments, one folder each, named after the env.

| Path | What |
|---|---|
| `colin1/` | env "Colin1 - R, full internet": setup script, package lists, CI checks. See its README |
| `scan-repo-deps.R` | what do my repos use (all branches) that this machine doesn't have? Works for any env |

## scan-repo-deps.R

Run in a cloud session:

```
Rscript claude-code/cloud/scan-repo-deps.R ../sc-nts-frame ../rr-tests
```
