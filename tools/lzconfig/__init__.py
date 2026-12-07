"""Turns the architects' Excel workbook into reviewed Terraform input files.

Flow: config/landing-zone.xlsx -> validate -> allocate IP ranges (lock file)
-> config/generated/*.tfvars.json. Run `python -m tools.lzconfig --help`.
"""
