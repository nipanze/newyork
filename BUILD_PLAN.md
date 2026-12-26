# BUILD_PLAN.md - Nipanze Admin Portal

## Product Direction

Nipanze is one Needs marketplace. Loans & Financing and Forex & Money Services are category
identities within that marketplace, not separate public marketplace modules.

- Parent request identity: `needs_requests`
- Loan details: `loan_requests`
- Forex details: `forex_requests`
- Shared category source: `need_categories` / Provider Services Catalog
- Shared offer discovery and contact reveal: Needs marketplace structures
- Specialized offers and agreements: preserved in the existing loan/Forex structures

The current Flutter implementation is not stored in this repository. Admin changes here must remain
compatible with the shared Supabase schema and the Flutter client.

## Implemented Admin Architecture

### Unified requests

- `/needs` lists all requests across categories.
- `/needs/[id]` shows shared and category-specific request detail.
- Category filtering includes Loans (`financial_services`) and Forex (`forex_money_services`).
- Country, status and search filtering remain URL-driven.
- Legacy `/loans` and `/forex` routes redirect to category-filtered Requests.

### Categories and providers

- `/categories` manages all category records.
- Category detail manages tier, plan access, country availability and capabilities.
- Loans and Forex retain specialized catalog controls:
  - loan product categories and purposes
  - enabled Forex currencies
- `/providers` and `/verifications` control provider eligibility and evidence.

### Markets

- Market pages show unified active request totals.
- Category availability is managed through `need_category_country_settings`.
- Existing country-level Forex controls remain compatibility configuration, not a separate
  marketplace.

### Dashboard

- Overview is organized around the unified Requests feed.
- Category cards link into `/needs` with category filters.
- KYC, providers, accounts, subscriptions and audit remain operational controls.

## Database Migration Work

The existing `sql/patch.sql` merge contains the unified parent implementation:

- adds request type and moderation fields to `needs_requests`
- removes the legacy financial-category guard
- adds `need_id` links from loan and Forex requests
- creates synchronization triggers
- preserves specialized foreign keys and records

No production database reset or data merge should be performed. Apply migrations explicitly and
document manual SQL steps.

## Implementation Roadmap

| Phase | Scope | State |
|---|---|---|
| 1 | Unified Requests list/detail and category controls | Implemented |
| 2 | Legacy route redirects to unified Requests | Implemented |
| 3 | Category-filtered overview and account activity links | Implemented |
| 4 | README/current architecture documentation | Implemented |
| 5 | Flutter routing/posting/discovery update | Outside this repository |
| 6 | Database migration application and production verification | Manual |
| 7 | End-to-end category, offer and verification tests | Pending |

## Required Flutter Work in the External Repository

- replace independent marketplace tabs with Needs discovery
- use `Post a Need` as the only universal posting entry point
- add category-driven specialized forms
- route Loans and Forex deep links to category-filtered Needs
- use unified marketplace Cubits/repositories where appropriate
- preserve specialized loan/Forex models, offers and agreements
- enforce provider capability and verification in server-side APIs

## Security and Migration Rules

- never delete or merge specialized tables simply for terminology changes
- never silently change category slugs or existing UUID relationships
- never expose public queries that bypass RLS
- never allow Flutter visibility to replace server authorization
- preserve legacy records, audit trails and contact reveal rules
- add reversible timestamped SQL migrations for future schema changes

## Verification Checklist

1. Post/generalize a request in a general category.
2. Post a request in `financial_services`.
3. Post a request in `forex_money_services`.
4. Confirm all appear in `/needs`.
5. Confirm category and country filters return correct records.
6. Confirm loan and Forex detail fields remain available.
7. Confirm eligible providers can offer and ineligible providers cannot.
8. Confirm verification and contact reveal restrictions remain intact.
9. Confirm existing records remain accessible after migration.
10. Confirm `/loans` and `/forex` no longer render separate destinations.
