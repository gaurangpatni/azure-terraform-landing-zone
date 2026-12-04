## What changes

<!-- One or two sentences. Which root(s): platform, dev, prod, or modules only? -->

## Why

<!-- Ticket, incident or request this answers. -->

## Checklist

- [ ] `terraform fmt -recursive` run
- [ ] Tests added or updated for module logic (`terraform test` in the module folder)
- [ ] Plan comment reviewed (when Azure OIDC is configured): no unexpected destroy or replace
- [ ] New resources carry the mandatory tags (they do if they use `module.naming.tags`)
- [ ] Any new `#checkov:skip` has a written reason
- [ ] Docs updated (module README, ADR if a design decision changed)
