# Nipanze Admin Portal

This repository is the Next.js and Supabase admin/control portal for the Nipanze platform.

Nipanze is a **need-first marketplace**:

```text
Nipanze
  -> Needs Marketplace
  -> Category
  -> Need Request
  -> Eligible Provider Offer
```

Loans & Financing and Forex & Money Services are categories inside the unified marketplace:

- Loans & Financing: category ID `financial_services`
- Forex & Money Services: category ID `forex_money_services`
- All other categories: authoritative IDs from the Provider Services Catalog / `need_categories`

The specialized loan and Forex tables remain preserved for their business workflows. They are
linked to the unified `needs_requests` parent record; they are not separate marketplace modules.

## Platform Surfaces

| Surface | Responsibility |
|---|---|
| Flutter app | User posting, marketplace discovery, provider offers, agreements and trust workflows |
| This portal | Moderation, verification, category controls, country availability, subscription and audit operations |
| Supabase | Shared auth, PostgreSQL data, storage, RLS and server-side authorization |

Nipanze is non-custodial. The platform does not hold funds, issue loans, execute foreign exchange,
provide escrow or move money between users.

## Admin Controls

- Unified Need request moderation and category filtering
- Loans and Forex remain visible with category-specific details and preserved moderation records
- Individual and organisation provider management
- Provider category activation and evidence review
- Capability, verification-tier and plan controls
- Per-category, per-country availability
- Category activation pricing and subscription pricing
- Identity/KYC review
- Accounts and audit logs
- Markets and system settings
- Marketer/referral operations

The dashboard navigation uses **Requests**, **Categories**, **Providers**, **Verifications**,
**Markets** and **Settings**. Legacy `/loans` and `/forex` URLs redirect into category-filtered
Requests views.

## Data Model

Important shared and specialized structures:

- `needs_requests`: unified parent request identity and shared listing information
- `need_categories`: authoritative user-facing category hierarchy
- `need_category_country_settings`: country/category availability
- `loan_requests`: loan-specific details linked by `need_id`
- `loan_offers`: loan-specific offer and agreement information
- `forex_requests`: Forex-specific details linked by `need_id`
- `forex_offers`: Forex-specific offer and agreement information
- `need_offers`: shared Need offer records where applicable
- `need_contact_reveals`: contact reveal records and restrictions
- `provider_capabilities` / `provider_category_activations`: provider eligibility
- `provider_capability_evidence`: category evidence and verification
- `profiles`, `subscriptions`, `subscription_prices`: accounts and entitlements
- `kyc_verifications`: identity verification

The SQL in `sql/patch.sql` contains the existing unified Needs migration/trigger logic. It:

- extends `needs_requests` with request type and moderation fields
- removes the legacy guard excluding financial categories from Needs
- links loan and Forex rows to unified parent records
- synchronizes existing and newly created specialized records into the unified feed
- preserves specialized data and relationships

Apply the shared SQL migrations in timestamped order before deploying client or dashboard changes.
Do not reset or overwrite production data. Preserve existing UUIDs, ownership, statuses, offers,
agreements, audit records and RLS policies.

## Provider Eligibility

Provider Services is the source of truth for categories, capabilities and evidence. A provider
must have the active, eligible capability for a category before making an offer. This requires
server-side enforcement across subscription plan, activation allowance, verification, country
availability and capability evidence.

Free, Provider and Pro plans remain supported. The database may retain the legacy `lender` enum
for backward compatibility and the dashboard maps it to Provider.

## Verification and Security

- Identity and provider verification remain category-specific.
- Loans and Forex retain financial-category restrictions and evidence requirements.
- RLS and server-side RPC checks are authorization; dashboard visibility is not authorization.
- Contact reveal restrictions and transaction records remain unchanged.
- Admin mutations use `requireAdmin()` and the service-role client only after authorization.
- Audit important moderation and configuration actions.

## Tech Stack

- Next.js 14 App Router
- React and TypeScript
- Tailwind CSS
- Supabase Auth and PostgreSQL
- Vercel or any Node-compatible host

## Local Development

Requirements:

- Node.js 18.18+
- npm
- A Supabase project with the required migrations applied

```bash
npm install
cp .env.example .env.local # if an environment template is present
npm run dev
```

Required environment variables:

```text
NEXT_PUBLIC_SUPABASE_URL
NEXT_PUBLIC_SUPABASE_ANON_KEY
SUPABASE_SERVICE_ROLE_KEY
```

Open `http://localhost:3000`. Unauthenticated users are redirected to `/login`; non-admin accounts
cannot access dashboard routes.

## Repository Structure

```text
app/(dashboard)/   Protected admin pages
app/api/admin/     Admin-only mutation routes
components/        Shared dashboard and action components
lib/admin/         Server-side admin helpers
lib/supabase/      Browser, server and admin Supabase clients
sql/               Timestamped migrations and merged schema/patch files
```

## Testing and Verification

Run the focused static/build checks:

```bash
npm run lint
npm run build
```

Before release, verify:

1. Loan and Forex records appear in `/needs`.
2. Category filters select `financial_services` and `forex_money_services`.
3. Specialized loan and Forex details remain intact.
4. General categories use the same request and offer flow.
5. Country/category availability filters work.
6. Eligible providers can offer; ineligible providers cannot.
7. Verification and contact-reveal restrictions remain server-side enforced.
8. Existing records, offers and agreements remain accessible.
9. Legacy loan/Forex admin URLs redirect to unified Requests.
10. No duplicate marketplace entries or posting flows remain.

## Outstanding Repository Boundary

This repository is the admin implementation and documentation surface. Flutter posting,
discovery, navigation and deep-link implementations must be changed in the Flutter repository
where those files are maintained. Database changes must be applied explicitly to the shared
Supabase project; this README does not deploy or rewrite production schema.
