export const loansAndFinancingCategorySlug = "financial_services";
export const loansAndFinancingCategoryName = "Loans and Financing";

export const loanFinancingServiceGroups = [
  { slug: "personal_financing", name: "Personal Financing" },
  { slug: "business_financing", name: "Business Financing" },
  { slug: "asset_financing", name: "Asset Financing" },
  { slug: "property_financing", name: "Property Financing" },
] as const;

const groupByCapabilitySlug: Record<string, string> = {
  personal_financing: "personal_financing",
  personal_loan_services: "personal_financing",
  emergency_loan_services: "personal_financing",
  salary_loan_services: "personal_financing",
  medical_financing: "personal_financing",
  agricultural_loan_services: "personal_financing",
  livestock_financing: "personal_financing",
  crop_financing: "personal_financing",
  farm_equipment_financing: "personal_financing",
  school_fees_financing: "personal_financing",
  university_financing: "personal_financing",
  education_loan_services: "personal_financing",
  travel_financing: "personal_financing",
  wedding_financing: "personal_financing",
  other_lifestyle_financing: "personal_financing",
  loan_services: "personal_financing",
  bank_loan_agent: "personal_financing",
  money_lender_private_lender: "personal_financing",
  other_financial_services: "personal_financing",
  business_financing: "business_financing",
  business_startup_financing: "business_financing",
  working_capital_financing: "business_financing",
  business_expansion_financing: "business_financing",
  sme_financing: "business_financing",
  asset_financing: "asset_financing",
  boda_boda_financing: "asset_financing",
  car_financing: "asset_financing",
  tuk_tuk_financing: "asset_financing",
  motorcycle_financing: "asset_financing",
  smartphone_financing: "asset_financing",
  laptop_financing: "asset_financing",
  heavy_machinery_financing: "asset_financing",
  equipment_financing: "asset_financing",
  property_financing: "property_financing",
  mortgage_financing: "property_financing",
  land_financing: "property_financing",
  property_development_financing: "property_financing",
};

const groupNameBySlug = new Map<string, string>(
  loanFinancingServiceGroups.map((group) => [group.slug, group.name]),
);

export function loanFinancingGroupSlug(
  categorySlug: string | null | undefined,
  capabilitySlug: string | null | undefined,
): string | null {
  if (categorySlug !== loansAndFinancingCategorySlug || !capabilitySlug) {
    return null;
  }
  return groupByCapabilitySlug[capabilitySlug] ?? null;
}

export function loanFinancingGroupName(
  categorySlug: string | null | undefined,
  capabilitySlug: string | null | undefined,
): string | null {
  const groupSlug = loanFinancingGroupSlug(categorySlug, capabilitySlug);
  return groupSlug ? groupNameBySlug.get(groupSlug) ?? null : null;
}

export function loanFinancingCapabilityLabel(
  categorySlug: string | null | undefined,
  capabilitySlug: string | null | undefined,
  fallbackLabel: string | null | undefined,
): string | null {
  if (categorySlug !== loansAndFinancingCategorySlug) {
    return fallbackLabel ?? null;
  }
  return (
    loanFinancingGroupName(categorySlug, capabilitySlug) ??
    loansAndFinancingCategoryName
  );
}
