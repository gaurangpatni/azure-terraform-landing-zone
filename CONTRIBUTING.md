# Contributing

All changes go through a pull request to `main`. The `terraform` workflow must pass before merge.

## Local checks

Run these from the repository root before you push. They match the CI jobs.

```bash
terraform fmt -recursive
for d in modules/* envs/*; do (cd "$d" && terraform init -backend=false -input=false >/dev/null && terraform validate); done
for d in modules/*; do (cd "$d" && terraform test); done
tflint --init && tflint --recursive --config "$(pwd)/.tflint.hcl"
checkov --directory . --framework terraform --compact --quiet
```

## Conventions

- One module per concern. A module never creates its own resource group; the environment root does.
- Names come from `modules/naming`. Do not hard-code resource names in env roots.
- Every variable has a `description` and a `type`. Add a `validation` block when a wrong value would only fail at apply time.
- Cost-heavy resources (Azure Firewall, Bastion, anything billed per hour) sit behind a boolean that defaults to `false`.
- A Checkov finding is fixed, not skipped. If a skip is the right call, add `#checkov:skip=<ID>:<reason>` on the resource.
- Design changes get a short ADR in `docs/adr/`.

## Diagrams

The SVGs in `docs/images/` are generated. Edit `docs/diagrams/build_diagrams.py` and run it; do not edit the SVG files by hand.

```bash
python3 docs/diagrams/build_diagrams.py
```
