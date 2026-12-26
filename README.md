# Nipanze Admin Portal

Control dashboard for the Nipanze non-custodial lending and forex marketplace.

This repository is the **admin/control portal** for the client-facing Flutter app described in
[README_Android.md](README_Android.md) and tracked in
[BUILD_PLAN_android.md](BUILD_PLAN_android.md). The Android app is where users post loan or forex
requests, browse the marketplace, make offers, complete KYC, and accept deals. This Next.js app is
where Nipanze operators supervise that same platform: accounts, KYC, markets, pricing, listings,
settings, transactions, and audit trails.

Nipanze does not hold funds, pool capital, issue loans, convert currency, or move money between
users. The admin portal must preserve that boundary: it moderates the marketplace and controls
platform configuration, but it is not a banking, lending, escrow, or bureau-de-change back office.

## Platform Relationship

| Surface | Purpose | Primary users |
|---|---|---|
| Flutter Android app | Public marketplace for loan and forex requests/offers | Clients, borrowers, lenders, forex participants |
| This Next.js portal | Internal control plane for marketplace operations | Admins, support, compliance, operations |
| Supabase project | Shared auth, database, storage, RLS, and operational data | Both apps |

The two apps share one account model, one Supabase project, and one database schema. Marketplace
capability is controlled by `subscription_plan`; operational authority is controlled only by
`profiles.is_admin = TRUE`.

The public subscription names are **Free**, **Provider**, and **Pro**. The database enum remains
`free | lender | pro` for backward compatibility; dashboard selections and displays map the legacy
`lender` value to **Provider**. Do not write a separate `provider` enum value or change the existing
Provider entitlement checks and pricing.

## What This Portal Controls

- **Overview**: platform KPIs, recent listings, active market count, pending KYC count.
- **Accounts**: user lookup, account status, country, subscription plan, admin access, and last sign-in.
- **Providers**: provider directory with Individual and Business / Organization identities,
  Company or Organization subtypes, private entity details, capability verification, active
  subscription eligibility, activation status, suspension/restoration controls, and
  activation/subscription history.
- **Provider categories**: Tier A/B/C verification policy, global availability, per-country overrides,
  and per-category plan access (all plans enabled by default).
- **Verifications**: editable identity, phone, provider-verification, evidence, and expiry
  requirements for the client app, plus review queues for capability evidence, subtype-aware
  business registration and institutional legitimacy documents, and role qualifications.
- **KYC review**: pending identity submissions, document viewing, approval, and rejection.
- **Loans**: loan listing oversight, request detail, offer visibility, cancellation/restoration, and persistent review flags.
- **Forex**: forex request oversight, cancellation/restoration, and persistent review flags.
- **Marketers**: referral agents, campaigns, referral attribution, rewards, payouts, risk review,
  and performance analytics for Nipanze-owned marketing rewards only.
- **Markets & pricing**: country/login activation, independent Forex availability, currency
  eligibility, category activation pricing, and subscription pricing by market.
- **Settings**: global and per-country `system_settings` overrides, including removing an override
  to restore its global default.
- **Transactions**: Nipanze revenue records for subscriptions and future platform fees only.
- **Audit logs**: read-only compliance and admin activity trail.

## Product Context

The Android planning files define Nipanze as one marketplace with two modules:

- **Loans**: structured loan requests and lender offers.
- **Forex**: peer-to-peer currency exchange requests and offers.

The launch market is Uganda, with expansion planned for Kenya, Tanzania, Rwanda, Nigeria, South
Africa, and Egypt. Each market can be activated independently for lending and forex. This portal is
the operational place where those switches and local subscription prices are managed.

## Tech Stack

| Layer | Technology |
|---|---|
| Frontend | Next.js 14 App Router, React, TypeScript |
| Styling | Tailwind CSS v4, local shadcn-style primitives in `components/ui` |
| Icons | `lucide-react` |
| Backend | Next.js Route Handlers |
| Database/Auth | Supabase PostgreSQL + Supabase Auth |
| Deployment target | Vercel or any Node-compatible Next.js host |

## Getting Started

Requirements:

- Node.js 18.18+
- npm
- A Supabase project with the Nipanze schema and seed/patch SQL applied
- At least one account where `profiles.is_admin = TRUE`

Install and run:

```bash
npm install
npm run dev
```

Open `http://localhost:3000`. Unauthenticated users are redirected to `/login`; authenticated
non-admin users are rejected by the admin gate.

## Environment Variables

Create `.env.local` with:

```bash
NEXT_PUBLIC_SUPABASE_URL=...
NEXT_PUBLIC_SUPABASE_ANON_KEY=...
SUPABASE_SERVICE_ROLE_KEY=...
```

`NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` are used by browser/server Supabase
clients for normal RLS-aware reads. `SUPABASE_SERVICE_ROLE_KEY` is server-only and is used for
email lookup on admin-protected server pages and in admin API routes after `requireAdmin()` confirms
the current user is an admin.

## Access Control

Admin access is enforced in three layers:

1. `middleware.ts` refreshes the Supabase session and redirects unauthenticated users.
2. `app/(dashboard)/layout.tsx` checks `profiles.is_admin` before rendering dashboard routes.
3. Mutating routes under `app/api/admin/**` call `requireAdmin()` before using the service-role
   Supabase client.

There is no separate dashboard-user table. Admins are normal Nipanze accounts with
`profiles.is_admin = TRUE`.

Provider activation requires
`sql/20261212015934_provider_activation_subscription_gating.sql` to be applied to the shared
Supabase database. The dashboard separates verification approval from activation: evidence and
company approval mark providers as verified or ready, while Provider/Pro subscription eligibility
and server-side activation determine whether offers can be made. Administrators can suspend or
restore individual capabilities through the Provider detail screen.

The configurable point and offer-security changes also require:

- `sql/20261212090000_provider_activation_points.sql`
- `sql/20261212100000_secure_provider_offer_eligibility.sql`
- `sql/20261212110000_provider_need_offer_precheck.sql`

The dashboard exposes point allowances, tier costs, required plans, and category activation
restrictions under Settings → Capability & Verification Policies.

## Repo Structure

```text
app/
  login/                     Admin login
  auth/callback/             Supabase auth callback
  (dashboard)/               Protected admin workspace
    dashboard/                KPIs and recent marketplace activity
    users/                    Account list and account detail
    providers/                Provider directory and profile detail
    verifications/            Provider evidence, company, and role review queues
    kyc/                      Identity review queue and detail
    loans/                    Loan listings and detail
    forex/                    Forex listing oversight
    countries/                Market activation and subscription pricing
    settings/                 Global and per-market settings
    transactions/             Platform revenue records
    audit-logs/               Compliance/event trail
  api/admin/                 Admin-only mutating route handlers
components/                  Dashboard UI and action components
lib/supabase/                Browser, server, middleware, admin, and guard clients
lib/types.ts                 Hand-maintained Supabase type subset
sql/                         Schema, seed, and feature patches
sqlx/                        Extra SQL patch copies/working SQL
README_Android.md            Client-facing Flutter product README
BUILD_PLAN_android.md        Client app technical plan and stage log
```

## Database Notes

The portal expects the same Supabase schema used by the Android app. Important tables include:

- `profiles`, `subscriptions`, `subscription_prices`
- `countries`, `currencies`, `system_settings`
- `loan_requests`, `loan_offers`
- `forex_requests`, `forex_offers`
- `kyc_verifications`
- `provider_capabilities`, `provider_category_profiles`, `provider_identity_presentations`,
  `provider_company_profiles`
- `provider_company_verification_submissions`, `provider_capability_evidence`,
  `provider_role_qualification_claims`
- `referrals`, `referral_marketers`, `referral_campaigns`, `referral_rewards`,
  `referral_payouts`, `referral_events`
- `transactions`, `audit_logs`

Some screens query newer tables defensively. For example, the Forex page displays a migration
message if `forex_requests` is not present yet. The Marketer department displays a migration
message until `sql/patch_marketer_department.sql` is applied. The base tables must already exist;
apply the relevant SQL patches in `sql/` as stages are enabled. The full `sql/schema.sql` also
contains the merged referral schema and demo data for fresh database setup.

Provider detail and verification screens read `entity_subtype` and optional organization details
from the shared `provider_company_profiles` table. Apply the provider entity subtype migration
from the Android repository before deploying the client and admin updates; existing rows default
to Company, and the admin continues to use the existing review workflow.

Referral-code regeneration also requires applying `sql/patch_marketer_admin_ops.sql` after the
Marketer department patch. This adds an atomic service-role-only database function to update both
the marketer and profile referral codes together.

Existing databases must also apply `sql/patch_admin_moderation.sql` to add persistent review flags
to loan and forex requests. Fresh databases created from `sql/schema.sql` already include these
columns.

For existing deployments, apply `sql/patch_provider_role_qualification_admin_permissions.sql`
after the role-qualification and audit tables exist. It grants the server-only role-review fallback
only the claim columns and audit insertion it needs.

Apply `sql/patch_category_market_control.sql` after the category, market, profile, subscription,
verification, trust, and audit schemas exist. It adds category tiers, per-country availability,
and per-category plan access for both user postings and provider services. All categories are
enabled for all three plans (`free`, `lender`, `pro`) by default. It filters unavailable categories
from public marketplace views and rejects new posts/offers/services when the category is disabled
for the user's market or plan.
Country-aware public category lists should call
`get_public_need_categories(country_code)`. Authenticated direct reads are also scoped to the
country saved on the user's profile. A separate mobile client should use this RPC when it needs
to display categories for a selected market.

## Demo Marketer Accounts

Fresh databases built from `sql/schema.sql` include demo marketer accounts. They remain normal
Nipanze users with extra marketer records attached to `profiles.id`. The additive
`sql/patch_marketer_department.sql` creates the admin/referral tables on an existing base schema;
it does not create test accounts.

All seeded auth users use `Test1234!` unless you changed the seed:

| Marketer | Email | Country | Code | Status |
|---|---|---|---|---|
| David Mukasa | `david.mukasa@gmail.com` | UG | `NIP-DAVID` | active |
| James Okello | `james.okello@outlook.com` | UG | `NIP-JAMES` | active, risk review |
| Wanjiru Kamau | `wanjiru.kamau@nipanze-ke.test` | KE | `NIP-WANJIRU` | active |
| Test User | `test.user@gmail.com` | UG | `NIP-TESTUG` | new |

## Admin Boundary

Admin actions should remain limited to platform governance:

- approving/rejecting KYC
- suspending/reactivating accounts
- granting/revoking admin access
- managing referral marketers, campaigns, rewards, and payout workflow for Nipanze marketing
  expenses
- toggling market availability
- managing subscription pricing and settings
- reviewing listings, audit logs, and platform revenue records

Admin actions must not create hidden custodial behavior. User-to-user lending, repayment,
settlement, and currency exchange happen outside Nipanze after controlled contact reveal.
Marketer rewards and payouts are Nipanze marketing expenses; they are not platform revenue and
must never be mixed with P2P loan or forex settlement funds.

## Scripts

```bash
npm run dev      # local development
npm run build    # production build
npm run start    # serve production build
npm run lint     # lint command configured by package.json
```

## Current Alignment With Android Plan

This portal maps to Stage 5, **Admin & Compliance**, from
[BUILD_PLAN_android.md](BUILD_PLAN_android.md). It also supports the active Stage 4.5 and Stage 4.7
work by exposing market toggles, subscription pricing, settings, loan oversight, and forex oversight.

When the Android app adds or changes marketplace behavior, update this README and the dashboard
screens so the admin portal remains the operational source of control for the same shared platform.
