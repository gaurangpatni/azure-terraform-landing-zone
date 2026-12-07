"""Read and build the architects' Excel workbook (config/landing-zone.xlsx).

Sheets:
  Start here  - how to fill the workbook, in plain words
  Platform    - one value per setting, filled once by the platform team
  Apps        - one row per application per environment, filled by architects
  Lists       - hidden; feeds the dropdowns
"""

from openpyxl import Workbook, load_workbook
from openpyxl.comments import Comment
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.worksheet.datavalidation import DataValidation

from . import rules

# (key, help text, dropdown list name or None, example value)
PLATFORM_FIELDS = [
    ("org_prefix", "2-5 lowercase letters. Starts every resource name.", None, "cnt"),
    ("primary_location", "Azure region for the hub and the apps.", "regions", "eastus2"),
    ("allowed_locations", "Regions Azure Policy allows, comma separated.", None, "eastus2,centralus"),
    ("cost_profile", "trial = no firewall or bastion, small SKUs. production = full hub.", "cost_profiles", "trial"),
    ("platform_subscription_id", "Subscription that holds the hub (GUID).", None, "00000000-0000-0000-0000-000000000001"),
    ("default_app_subscription_id", "Subscription where apps land unless a row names its own (GUID).", None, "00000000-0000-0000-0000-000000000002"),
    ("management_group_id", "Optional. Policies are assigned here; blank = platform subscription.", None, ""),
    ("hub_address_space", "Hub network range, a /22 (for example 10.0.0.0/22).", None, "10.0.0.0/22"),
    ("spoke_address_pool", "Range the tool cuts app networks from. A /12 holds 4,096 /24 spokes.", None, "10.64.0.0/12"),
    ("policy_mode", "enforce = deny bad deployments. audit-only = report them.", "policy_modes", "enforce"),
    ("log_retention_days", "Log Analytics retention, 30-730.", None, 30),
    ("platform_budget_monthly", "Monthly budget for the platform resource groups.", None, 100),
    ("alert_email", "Mailbox for budget and platform alerts.", None, "platform-team@example.com"),
    ("platform_owner", "Owner tag for platform resources (email).", None, "platform-team@example.com"),
    ("platform_cost_centre", "Cost-centre tag for platform resources.", None, "CC-1000"),
]

# (key, header help, dropdown list name or None, column width)
APP_COLUMNS = [
    ("app_name", "Short name, 2-12 lowercase letters/digits, starts with a letter.", None, 14),
    ("environment", "dev, test or prod.", "environments", 12),
    ("pattern", "iaas = VM scale sets. paas = App Service. serverless = Functions.", "patterns", 12),
    ("database", "sqlserver / postgresql (iaas, paas) or cosmosdb (serverless) or none.", "databases", 12),
    ("public_ingress", "none = private only. appgw-waf = public through Application Gateway WAF.", "ingress", 14),
    ("compute_size", "small, medium or large. Mapped to SKUs in Terraform.", "sizes", 12),
    ("instance_count", "1-10. prod iaas/paas needs at least 2.", None, 10),
    ("spoke_size", "/24 (default), /23 or /22.", "spoke_sizes", 10),
    ("data_classification", "public, internal or confidential.", "classifications", 14),
    ("criticality", "low, medium or high.", "criticality", 11),
    ("owner_email", "Owner tag and budget alert recipient.", None, 26),
    ("cost_centre", "Cost-centre tag, for example CC-2040.", None, 12),
    ("budget_monthly", "Monthly budget for this app's resource group.", None, 10),
    ("admin_group_object_id", "Entra ID group object ID. Gets Contributor on the app and DB admin.", None, 38),
    ("subscription_id", "Optional. Blank = default app subscription. A GUID = own subscription.", None, 38),
    ("notes", "Free text. Not used by Terraform.", None, 30),
]

LISTS = {
    "regions": list(rules.REGIONS),
    "environments": rules.ENVIRONMENTS,
    "patterns": rules.PATTERNS,
    "databases": rules.DATABASES,
    "ingress": rules.INGRESS,
    "sizes": rules.SIZES,
    "spoke_sizes": rules.SPOKE_SIZES,
    "classifications": rules.CLASSIFICATIONS,
    "criticality": rules.CRITICALITY,
    "cost_profiles": rules.COST_PROFILES,
    "policy_modes": rules.POLICY_MODES,
}

GROUP = "11111111-1111-1111-1111-111111111111"
EXAMPLE_APPS = [
    ["shop", "prod", "iaas", "sqlserver", "appgw-waf", "medium", 2, "/24", "confidential", "high",
     "shop-team@example.com", "CC-2040", 400, GROUP, "", "Online shop: VM scale sets + Azure SQL"],
    ["crm", "dev", "paas", "postgresql", "none", "small", 1, "/24", "internal", "medium",
     "crm-team@example.com", "CC-2050", 80, GROUP, "", "CRM: App Service + PostgreSQL"],
    ["crm", "prod", "paas", "postgresql", "appgw-waf", "medium", 2, "/24", "internal", "high",
     "crm-team@example.com", "CC-2050", 300, GROUP, "", ""],
    ["events", "dev", "serverless", "cosmosdb", "none", "small", 1, "/24", "internal", "low",
     "events-team@example.com", "CC-2060", 50, GROUP, "", "Event processing: Functions + Cosmos DB"],
]

START_HERE = [
    "How to use this workbook",
    "",
    "1. Platform sheet: the platform team fills this once. Change it rarely.",
    "2. Apps sheet: add one row per application per environment (for example crm/dev and crm/prod).",
    "3. Use the dropdowns. Hover over a header to see what the column means.",
    "4. Save the file, then run:  python -m tools.lzconfig generate",
    "   The tool checks every row, gives each new app a free IP range and writes",
    "   config/generated/*.tfvars.json. It stops with a clear message if a row is wrong.",
    "5. Commit the workbook AND the generated files in one pull request.",
    "   Reviewers read the generated JSON; CI fails if it does not match this workbook.",
    "6. After merge, the deploy pipeline creates or updates only the apps that changed.",
    "",
    "Removing a row does not delete the app. Its IP range stays reserved until someone",
    "destroys the app and runs:  python -m tools.lzconfig release <app>-<env>",
]

HEADER_FILL = PatternFill("solid", fgColor="1F4E78")
HEADER_FONT = Font(bold=True, color="FFFFFF")


def _list_ref(name):
    col = list(LISTS).index(name) + 1
    letter = chr(ord("A") + col - 1)
    return f"=Lists!${letter}$2:${letter}${len(LISTS[name]) + 1}"


def build_template(path, apps=None, platform=None):
    """Write a workbook with dropdowns. `apps`/`platform` override the examples."""
    wb = Workbook()
    start = wb.active
    start.title = "Start here"
    for i, line in enumerate(START_HERE, start=1):
        start.cell(row=i, column=1, value=line)
    start["A1"].font = Font(bold=True, size=14)
    start.column_dimensions["A"].width = 100

    lists = wb.create_sheet("Lists")
    for c, (name, values) in enumerate(LISTS.items(), start=1):
        lists.cell(row=1, column=c, value=name)
        for r, v in enumerate(values, start=2):
            lists.cell(row=r, column=c, value=v)
    lists.sheet_state = "hidden"

    plat = wb.create_sheet("Platform", 1)
    for c, title in enumerate(["setting", "value", "what it means"], start=1):
        cell = plat.cell(row=1, column=c, value=title)
        cell.fill, cell.font = HEADER_FILL, HEADER_FONT
    values = dict((k, ex) for k, _, _, ex in PLATFORM_FIELDS)
    values.update(platform or {})
    for r, (key, help_text, dropdown, _) in enumerate(PLATFORM_FIELDS, start=2):
        plat.cell(row=r, column=1, value=key).font = Font(bold=True)
        plat.cell(row=r, column=2, value=values[key])
        plat.cell(row=r, column=3, value=help_text)
        if dropdown:
            dv = DataValidation(type="list", formula1=_list_ref(dropdown), allow_blank=False)
            plat.add_data_validation(dv)
            dv.add(f"B{r}")
    plat.column_dimensions["A"].width = 30
    plat.column_dimensions["B"].width = 40
    plat.column_dimensions["C"].width = 80

    sheet = wb.create_sheet("Apps", 2)
    for c, (key, help_text, dropdown, width) in enumerate(APP_COLUMNS, start=1):
        cell = sheet.cell(row=1, column=c, value=key)
        cell.fill, cell.font = HEADER_FILL, HEADER_FONT
        cell.alignment = Alignment(wrap_text=True)
        cell.comment = Comment(help_text, "landing zone")
        letter = cell.column_letter
        sheet.column_dimensions[letter].width = width
        if dropdown:
            dv = DataValidation(type="list", formula1=_list_ref(dropdown), allow_blank=True)
            sheet.add_data_validation(dv)
            dv.add(f"{letter}2:{letter}1000")
    for r, row in enumerate(EXAMPLE_APPS if apps is None else apps, start=2):
        for c, value in enumerate(row, start=1):
            sheet.cell(row=r, column=c, value=value)
    sheet.freeze_panes = "B2"
    wb.active = 1
    wb.save(path)


def _clean(value):
    if value is None:
        return ""
    if isinstance(value, float) and value.is_integer():
        return int(value)
    if isinstance(value, str):
        return value.strip()
    return value


def read(path):
    """Return (platform dict, list of app dicts with their Excel row number)."""
    wb = load_workbook(path, data_only=True, read_only=True)
    for name in ("Platform", "Apps"):
        if name not in wb.sheetnames:
            raise ValueError(f"{path}: sheet '{name}' is missing")

    platform = {}
    for row in wb["Platform"].iter_rows(min_row=2, values_only=True):
        if row and row[0]:
            platform[str(row[0]).strip()] = _clean(row[1] if len(row) > 1 else None)

    rows = list(wb["Apps"].iter_rows(values_only=True))
    header = [str(h).strip() if h else "" for h in rows[0]]
    expected = [k for k, *_ in APP_COLUMNS]
    if header[: len(expected)] != expected:
        raise ValueError(
            f"{path}: Apps sheet columns changed. Expected: {', '.join(expected)}"
        )
    apps = []
    for number, row in enumerate(rows[1:], start=2):
        values = [_clean(v) for v in row[: len(expected)]]
        if all(v == "" for v in values):
            continue  # blank line between groups of apps is fine
        app = dict(zip(expected, values))
        app["_row"] = number
        apps.append(app)
    wb.close()
    return platform, apps
