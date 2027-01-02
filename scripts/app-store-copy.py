#!/usr/bin/env python3
"""Check or export the English and German version 1.0 fields. No external calls."""
import argparse
import csv
import json
from pathlib import Path
import posixpath
import re

ROOT = Path(__file__).resolve().parents[1]
GUIDE = ROOT / "docs/release/APP_STORE_SUBMISSION_V1.md"
PROMPTS = ROOT / "docs/release/FUNCTIONAL_GO_NO_GO_PROMPTS_V1.md"
DEVICE_CHECKS = ROOT / "docs/release/TESTFLIGHT_ACCEPTANCE_V1.md"
START = ROOT / "docs/release/APP_STORE_START_DE.md"
PAYWALL = ROOT / "superwall/paywalls/wanderful-dein-n-chstes-abenteuer/config.ts"
CAPTURE_SIZES = ("1206x2622", "1320x2868")
ASC_FIELDS = ROOT / "docs/release/app-store-v1/asc-fields.json"

# The names App Store Connect returns for ageRatingDeclarations.
AGE_BOOLEANS = (
    "advertising", "ageAssurance", "parentalControls", "unrestrictedWebAccess", "userGeneratedContent",
    "socialMedia", "socialMediaAgeRestricted", "messagingAndChat", "sharedLocation",
    "datingAndRelationships", "gambling", "lootBox", "healthOrWellnessTopics",
)
AGE_LEVELS = (
    "alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
    "medicalOrTreatmentInformation", "profanityOrCrudeHumor", "sexualContentGraphicAndNudity",
    "sexualContentOrNudity", "horrorOrFearThemes", "matureOrSuggestiveThemes", "violenceCartoonOrFantasy",
    "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic",
)
AGE_OTHERS = {
    "kidsAgeBand": ("null",),
    "ageRatingOverride": ("NONE",),
    "ageRatingOverrideV2": ("EIGHTEEN_PLUS",),
    "koreaAgeRatingOverride": ("NONE",),
    "developerAgeRatingInfoUrl": ("null",),
    "gracRatingClassificationNumber": ("null",),
}
CATEGORIES = {"Navigation": "NAVIGATION", "Travel": "TRAVEL", "Health & Fitness": "HEALTH_AND_FITNESS"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique(pattern, source, field):
    matches = re.findall(pattern, source, re.MULTILINE)
    require(len(matches) == 1, f"Expected one {field} in the submission guide")
    return matches[0]


def fields(guide, contract, paywall):
    result = {}
    links = contract["public_link_configuration"]

    def add(key, value, limit, minimum=1):
        require(minimum <= len(value) <= limit and value.strip() == value,
                f"{key} must contain {minimum}–{limit} characters without surrounding spaces")
        require(not re.search(r"<[^>]*>|\b(?:TODO|TBD|placeholder)\b", value, re.I),
                f"{key} contains markup or unfinished text")
        result[key + ".txt"] = value

    def note(header, name):
        copy = unique(header + r"[^\n]*\n(?:(?!^```).*\n)*^```text\n([\s\S]*?)\n```$", guide, name)
        add("review/" + name, copy, 4000)
        return copy

    review = note(r"^## 5\. App Review notes", "app")
    flags = contract["feature_flags"]
    require(all(flags[name] == "true" for name in (
        "RESEARCH_GUIDED_PLANNING_ENABLED", "REMOTE_INTENT_ENABLED", "SUPERWALL_ENABLED",
        "WANDERFUL_ACCOUNT_ENABLED", "WANDERFUL_APPLE_SIGN_IN_ENABLED", "ROUTE_WEATHER_ENABLED",
    )), "Recheck the submission copy after changing the V1 feature set")
    require(all(text in review for text in (
        "No account or sign-in is required.", "Sign in with Apple", "Delete account",
        "Apple Weather", "Google Gemini", "restore purchases",
    )), "Check guest access, deletion, weather, planning and restore in the review notes")
    require(all(text in review for text in (
        "CHAT WITH BUDDY (AI)", "Google Gemini writes his answers", "To report an answer",
    )), "Say in the review notes how to reach the chat, who answers and how to report an answer")
    products = dict(re.findall(r'^\s+(weekly|annual): "([^"]+)"', paywall, re.MULTILINE))
    require(products.keys() == {"annual", "weekly"} and len(set(products.values())) == 2,
            "Expected two distinct subscription IDs in the code paywall")
    for period, product in products.items():
        require(product in review, f"Missing {period} product ID in App Review notes")
        note(f"^Review notes for the {period} product", period)
        add(f"subscriptions/{period}/product-id", product, 100)

    for index, (locale, title, labels, privacy_key) in enumerate((
        ("en-US", "English", ["Name", "Subtitle", "Promotional text", "Keywords"], "EN_"),
        ("de-DE", "German", ["Name", "Untertitel", "Werbetext", "Keywords"], ""),
    )):
        section = unique(r"^### " + title + r" .*\n([\s\S]+?)^### ", guide, locale)
        for header, key in (("Beta App Description", "description"), ("What to Test", "what-to-test")):
            beta = unique(r"^### " + header + r" \(" + locale + r"\)\n\n```text\n([\s\S]*?)\n```$",
                          guide, f"{locale} {header}")
            add(f"testflight/{locale}/{key}", beta, 4000)
            if key == "what-to-test":
                checks = ("Profile > Account", "Weather") if index == 0 else ("Profil > Konto", "Routenwetter")
                require(all(text in beta for text in (*checks, "TestFlight", "Buddy")),
                        f"Check account, weather and sandbox instructions in {locale}")
        for label, key, limit in zip(labels, ["name", "subtitle", "promotional-text", "keywords"],
                                     [30, 30, 170, 100]):
            value, count = unique(r"^\| " + label + r" \| `([^`]+)` \| ([^|]+) \|$", section, label)
            add(f"{locale}/{key}", value, limit, 2 if key == "name" else 1)
            require(count.split()[0] == str(len(value)), f"Stale {locale} {key} count")
            if key == "keywords":
                size = len(value.encode("utf-8"))
                require(size <= 100 and all(len(w.strip()) > 2 for w in value.split(",")),
                        f"{locale} keywords must fit 100 UTF-8 bytes with at least 3 characters per term")
                if size != len(value):
                    require(count.endswith(f"/ {size} Bytes"), f"Stale {locale} byte count")

        count, description = unique(
            r"^(?:Description|Beschreibung) — ([\d,.]+) / .*\n\n```text\n([\s\S]*?)\n```$",
            section, f"{locale} description")
        add(f"{locale}/description", description, 4000)
        require(("Buddy answers with AI." if index == 0 else "Buddy antwortet mit KI.") in description,
                f"Say in the {locale} description that Buddy is an AI")
        require(int(re.sub(r"\D", "", count)) == len(description), f"Stale {locale} description count")
        privacy = links[f"WANDERFUL_PRIVACY_POLICY_{privacy_key}URL"]
        require(privacy in description and links["WANDERFUL_TERMS_OF_USE_URL"] in description,
                f"Check {locale} privacy and EULA links")
        for label, key, expected in (
            ("Support", "support-url", links["WANDERFUL_SUPPORT_URL"]),
            ("Privacy Policy", "privacy-policy-url", privacy),
            ("Marketing", "optional-marketing-url-after-launch", None),
        ):
            row = unique(r"^\| " + label + r" URL [^\n]+$", guide, label)
            urls = re.findall(r"`(https://[^`\s]+)`", row)
            require(len(urls) == 2 and (expected is None or urls[index] == expected),
                    f"Check {locale} {label} URL")
            add(f"{locale}/{key}", urls[index], 2048)
        for period, product in products.items():
            name, detail = unique(r"^\| " + locale + r" \| `" + re.escape(product)
                                  + r"` \| `([^`\n]+)` \| `([^`\n]+)` \|$", guide, f"{locale} {period}")
            add(f"subscriptions/{period}/{locale}/display-name", name, 30, 2)
            add(f"subscriptions/{period}/{locale}/description", detail, 45)
    return result


def age_rating(guide):
    section = unique(r"^## 4\. Age rating\n([\s\S]+?)^## 5\. ", guide, "age rating section")
    rows = re.findall(r"^\| `(\w+)` \| `(\w+)` \| [^|\n]+ \|$", section, re.MULTILINE)
    answers = dict(rows)
    expected = {*AGE_BOOLEANS, *AGE_LEVELS, *AGE_OTHERS}
    require(len(rows) == len(answers) and set(answers) == expected,
            f"Answer each age rating field once; check {sorted(set(answers) ^ expected)}")
    result = {}
    for name, value in rows:
        allowed = (("true", "false") if name in AGE_BOOLEANS else
                   ("NONE", "INFREQUENT_OR_MILD", "FREQUENT_OR_INTENSE", "INFREQUENT", "FREQUENT")
                   if name in AGE_LEVELS else AGE_OTHERS[name])
        require(value in allowed, f"Check the age rating answer for {name}")
        result[name] = {"true": True, "false": False, "null": None}.get(value, value)
    return result


def asc_fields(guide, contract, copy):
    """Everything typed into App Store Connect, taken from the checked copy."""
    text = lambda key: copy[key + ".txt"]
    locales = ("en-US", "de-DE")

    def category(rank):
        name = unique(r"^\| " + rank + r" \| \*\*([^*]+)\*\* \|", guide, f"{rank} category")
        require(name in CATEGORIES, f"Unknown {rank} category {name}")
        return CATEGORIES[name]

    return {
        "_generated": "From docs/release/APP_STORE_SUBMISSION_V1.md. Edit that file, then run "
                      "python3 scripts/app-store-copy.py --write-asc-fields.",
        "app": {"appleId": "6848115006", "bundleId": contract["product"]["bundle_identifier"],
                "sku": "WANDERFUL-IOS-001", "primaryLocale": "en-US", "versionString": "1.0",
                "price": "Free", "contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"},
        "appInfo": {
            "primaryCategory": category("Primary"),
            "secondaryCategory": category("Secondary"),
            "localizations": {locale: {
                "name": text(f"{locale}/name"),
                "subtitle": text(f"{locale}/subtitle"),
                "privacyPolicyUrl": text(f"{locale}/privacy-policy-url"),
            } for locale in locales},
        },
        "appStoreVersion": {
            "copyright": "2026 {{COPYRIGHT_HOLDER}}",
            "releaseType": "MANUAL",
            "localizations": {locale: {
                "description": text(f"{locale}/description"),
                "keywords": text(f"{locale}/keywords"),
                "promotionalText": text(f"{locale}/promotional-text"),
                "supportUrl": text(f"{locale}/support-url"),
                "marketingUrl": None,
                "whatsNew": None,
            } for locale in locales},
        },
        "ageRatingDeclaration": age_rating(guide),
        "appStoreReviewDetail": {
            "demoAccountRequired": False,
            "contactFirstName": "{{CONTACT_FIRST_NAME}}",
            "contactLastName": "{{CONTACT_LAST_NAME}}",
            "contactEmail": "{{CONTACT_EMAIL}}",
            "contactPhone": "{{CONTACT_PHONE}}",
            "notes": text("review/app"),
        },
        "subscriptionGroup": {"referenceName": "Wanderful Premium",
                              "localizations": {locale: {"name": "Wanderful Premium"} for locale in locales}},
        "subscriptions": [{
            "productId": text(f"subscriptions/{period}/product-id"),
            "reviewNote": text(f"review/{period}"),
            "localizations": {locale: {
                "name": text(f"subscriptions/{period}/{locale}/display-name"),
                "description": text(f"subscriptions/{period}/{locale}/description"),
            } for locale in locales},
        } for period in ("annual", "weekly")],
        "testFlight": {locale: {
            "betaAppDescription": text(f"testflight/{locale}/description"),
            "whatsNew": text(f"testflight/{locale}/what-to-test"),
        } for locale in locales},
        "exportCompliance": {"usesNonExemptEncryption": False},
        "ownerFillsIn": ["{{COPYRIGHT_HOLDER}}", "{{CONTACT_FIRST_NAME}}", "{{CONTACT_LAST_NAME}}",
                         "{{CONTACT_EMAIL}}", "{{CONTACT_PHONE}}"],
        "ownerConfirms": ["app.contentRightsDeclaration (section 8, provider checks)"],
        "notInThisFile": ["screenshots (section 7)", "App Privacy answers (section 3)",
                          "territories and prices (already set for the subscriptions)"],
    }


def asc_json(guide, contract, copy):
    return json.dumps(asc_fields(guide, contract, copy), ensure_ascii=False, indent=2) + "\n"


def worksheets(guide, prompts):
    """Derive the local capture plan and blank device log from the same reviewed copy."""
    captions = re.findall(r"^\| (\d+) \| ([^|\n]+) \| ([^|\n]+) \| (\d+) \| ([^|\n]+) \| (\d+) \|$",
                          guide, re.MULTILINE)
    require([int(row[0]) for row in captions] == list(range(1, 9)), "Expected eight ordered capture rows")
    captures = [("locale", "pixels", "position", "screen", "caption", "captured", "reviewed")]
    for locale in ("en-US", "de-DE"):
        for size in CAPTURE_SIZES:
            for number, screen, en, en_count, de, de_count in captions:
                require(len(en) == int(en_count) and len(de) == int(de_count),
                        f"Check caption length for capture {number}")
                captures.append((locale, size, number, screen, en if locale == "en-US" else de, "", ""))

    cases = re.findall(r"^\| (\d+) \| (en|de) \| ([^|\n]+) \| ([^|\n]+) \| ([^|\n]+) \|$",
                       prompts, re.MULTILINE)
    require([int(row[0]) for row in cases] == list(range(1, 26)), "Expected 25 ordered routing cases")
    trials = [("case", "language", "activity", "prompt", "checks", "build", "backend_revision",
               "outcome", "seconds", "distance_km", "notes")]
    for number, locale, activity, prompt, checks in cases:
        trials.append((number, locale, activity, prompt, checks.strip("*"), "", "", "", "", "", ""))
    return {"screenshot-plan.csv": captures, "testflight/route-checks.csv": trials}


def privacy_worksheet(guide, contract):
    """Keep disclosures, expected manifest entries and final decisions separate."""
    groups = {
        "Contact Info (name, email, phone, address, other)": (
            "Name", "Email Address", "Phone Number", "Physical Address", "Other User Contact Info"),
        "Health & Fitness": ("Health", "Fitness"),
        "Financial Info": ("Payment Info", "Credit Info", "Other Financial Info"),
        "Location — Precise": ("Precise Location",),
        "Location — Coarse": ("Coarse Location",),
        "Surroundings, Body": ("Environment Scanning", "Hands", "Head"),
    }
    manifest = contract["privacy_manifest"]
    declarations = {}
    for source, contents in {"Wanderful": manifest["expected"], **manifest["embedded_expected"]}.items():
        require(contents.get("NSPrivacyTracking") is False, "Reassess the draft tracking answer")
        for item in contents.get("NSPrivacyCollectedDataTypes", []):
            key = item["NSPrivacyCollectedDataType"]
            require(item["NSPrivacyCollectedDataTypeTracking"] is False, f"Check tracking for {key}")
            link = "linked" if item["NSPrivacyCollectedDataTypeLinked"] else "unlinked"
            purposes = ", ".join(p.removeprefix("NSPrivacyCollectedDataTypePurpose")
                                 for p in item["NSPrivacyCollectedDataTypePurposes"])
            declarations.setdefault(key, []).append(f"{source.split('/')[0]} ({link}, {purposes})")

    rows = [("data_type", "draft_collected", "draft_linked", "draft_tracking", "draft_purposes",
             "reason", "expected_manifest", "final_collected", "final_linked", "final_tracking",
             "final_purposes", "evidence")]
    table = unique(r"^\| Apple data type \|[^\n]+\n\| ---[^\n]*\n((?:\|[^\n]+\n)+)",
                   guide, "privacy table")
    for line in table.splitlines():
        cells = [c.strip().replace("**", "").replace("`", "") for c in line.strip("|").split("|")]
        require(len(cells) == 6 and all(cells[:5]), "Incomplete App Privacy row")
        title, collected, linked, tracking, purposes, reason = cells
        for name in groups.get(title, (title.split(" — ")[-1],)):
            expected = declarations.pop("NSPrivacyCollectedDataType" + name.replace(" ", ""), [])
            if expected:
                require(collected == "Yes" and tracking == "No", f"Reconcile manifest and guide for {name}")
            rows.append((name, collected, linked, tracking, purposes, reason, " / ".join(expected),
                         "", "", "", "", ""))
    require(not declarations, "A privacy manifest data type is missing from the guide")
    require(len(rows) == 36 and len({row[0] for row in rows[1:]}) == 35, "Expected 35 distinct Apple data types")
    return rows


def standalone_guide(guide):
    """Keep local links usable after taking the review pack out of the repository."""
    def relative_link(match):
        label, target = match.groups()
        if target.endswith("/" + ASC_FIELDS.name):
            return f"[{label}]({ASC_FIELDS.name})"
        if target in (DEVICE_CHECKS.name, PROMPTS.name):
            return f"[{label}](testflight/{target})"
        repo_file = posixpath.normpath(f"docs/release/{target}")
        return f"{label} (repository file `{repo_file}`)"

    return re.sub(r"\[([^\]\n]+)\]\(((?!https?://)[^)\n]+\.(?:md|json))\)", relative_link, guide)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, help="Create a new directory of plain-text drafts")
    parser.add_argument("--write-asc-fields", action="store_true",
                        help=f"Rewrite {ASC_FIELDS.relative_to(ROOT)} from the submission guide")
    args = parser.parse_args()
    guide = GUIDE.read_text(encoding="utf-8")
    contract = json.loads((ROOT / "scripts/release-contract.json").read_text(encoding="utf-8"))
    try:
        copy = fields(guide, contract, PAYWALL.read_text(encoding="utf-8"))
        prompts = PROMPTS.read_text(encoding="utf-8")
        checks = DEVICE_CHECKS.read_text(encoding="utf-8")
        instructions = START.read_text(encoding="utf-8")
        require(contract["product"]["bundle_identifier"] in instructions, "Check German bundle identifier")
        sheets = worksheets(guide, prompts)
        sheets["privacy-checks.csv"] = privacy_worksheet(guide, contract)
        entry = asc_json(guide, contract, copy)
        if args.write_asc_fields:
            ASC_FIELDS.write_text(entry, encoding="utf-8")
        require(ASC_FIELDS.read_text(encoding="utf-8") == entry,
                f"{ASC_FIELDS.name} differs from the guide; run with --write-asc-fields")
        if args.output:
            args.output.mkdir()
            for filename, value in copy.items():
                target = args.output / filename
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(value, encoding="utf-8")
            (args.output / GUIDE.name).write_text(standalone_guide(guide), encoding="utf-8")
            (args.output / "LIESMICH.md").write_text(instructions, encoding="utf-8")
            (args.output / ASC_FIELDS.name).write_text(entry, encoding="utf-8")
            (args.output / "testflight" / PROMPTS.name).write_text(prompts, encoding="utf-8")
            (args.output / "testflight" / DEVICE_CHECKS.name).write_text(checks, encoding="utf-8")
            for filename, rows in sheets.items():
                with (args.output / filename).open("w", encoding="utf-8-sig", newline="") as output:
                    csv.writer(output).writerows(rows)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
    print(f"Checked {len(copy)} draft fields for two languages and two subscriptions. No upload.")


if __name__ == "__main__":
    main()
