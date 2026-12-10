import { CAMPAIGN_STATUS_OPTIONS } from "@/lib/admin/marketers";
import { SUBSCRIPTION_PLANS } from "@/lib/types";

const REWARD_TYPES = ["fixed", "tiered", "manual"] as const;
const ELIGIBLE_PLANS = SUBSCRIPTION_PLANS;

export type CampaignInput = {
  name: string;
  description: string | null;
  country: string | null;
  start_date: string | null;
  end_date: string | null;
  status: (typeof CAMPAIGN_STATUS_OPTIONS)[number];
  qualification_event: string;
  reward_type: (typeof REWARD_TYPES)[number];
  reward_amount: number;
  reward_currency: string;
  max_reward_per_referral: number | null;
  campaign_budget: number | null;
  max_referrals: number | null;
  eligible_plans: string[];
  terms: string | null;
};

export function validateCampaignInput(value: unknown): { data?: CampaignInput; error?: string } {
  if (!value || typeof value !== "object") return { error: "Campaign data must be an object." };
  const body = value as Record<string, unknown>;

  const name = typeof body.name === "string" ? body.name.trim() : "";
  const qualificationEvent =
    typeof body.qualification_event === "string" ? body.qualification_event.trim() : "";
  const rewardCurrency =
    typeof body.reward_currency === "string" ? body.reward_currency.trim().toUpperCase() : "";
  const rewardType = body.reward_type;
  const status = body.status ?? "draft";
  const rewardAmount = body.reward_amount;
  const eligiblePlans = body.eligible_plans;

  if (!name) return { error: "Campaign name is required." };
  if (name.length > 120) return { error: "Campaign name must be 120 characters or fewer." };
  if (!qualificationEvent) return { error: "Qualification event is required." };
  if (qualificationEvent.length > 100) return { error: "Qualification event must be 100 characters or fewer." };
  if (!REWARD_TYPES.includes(rewardType as (typeof REWARD_TYPES)[number])) {
    return { error: "Choose a supported reward type." };
  }
  if (!CAMPAIGN_STATUS_OPTIONS.includes(status as (typeof CAMPAIGN_STATUS_OPTIONS)[number])) {
    return { error: "Choose a supported campaign status." };
  }
  if (
    typeof rewardAmount !== "number" ||
    !Number.isSafeInteger(rewardAmount) ||
    rewardAmount < 0
  ) {
    return { error: "Reward amount must be a non-negative whole number." };
  }
  if (!/^[A-Z]{3}$/.test(rewardCurrency)) return { error: "Reward currency must be a 3-letter code." };
  if (
    !Array.isArray(eligiblePlans) ||
    eligiblePlans.some((plan) => !ELIGIBLE_PLANS.includes(plan as (typeof ELIGIBLE_PLANS)[number]))
  ) {
    return { error: "Eligible plans must be selected from Free, Provider plan, or Pro." };
  }
  if (eligiblePlans.length === 0) return { error: "Select at least one eligible plan." };

  const optionalInteger = (key: string) => {
    const raw = body[key];
    if (raw === null || raw === undefined || raw === "") return { value: null };
    if (typeof raw !== "number" || !Number.isSafeInteger(raw) || raw < 0) {
      return { error: `${key.replaceAll("_", " ")} must be a non-negative whole number.` };
    }
    return { value: raw };
  };
  const maxReward = optionalInteger("max_reward_per_referral");
  const budget = optionalInteger("campaign_budget");
  const maxReferrals = optionalInteger("max_referrals");
  if (maxReward.error) return { error: maxReward.error };
  if (budget.error) return { error: budget.error };
  if (maxReferrals.error) return { error: maxReferrals.error };

  const dateValue = (key: string) => {
    const raw = body[key];
    if (raw === null || raw === undefined || raw === "") return { value: null };
    if (typeof raw !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(raw)) {
      return { error: `${key.replaceAll("_", " ")} must be a valid date.` };
    }
    const date = new Date(`${raw}T00:00:00.000Z`);
    if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== raw) {
      return { error: `${key.replaceAll("_", " ")} must be a valid date.` };
    }
    return { value: raw };
  };
  const start = dateValue("start_date");
  const end = dateValue("end_date");
  if (start.error) return { error: start.error };
  if (end.error) return { error: end.error };
  if (start.value && end.value && start.value > end.value) {
    return { error: "End date must be on or after the start date." };
  }

  const description =
    typeof body.description === "string" && body.description.trim() ? body.description.trim() : null;
  const terms = typeof body.terms === "string" && body.terms.trim() ? body.terms.trim() : null;
  const country = typeof body.country === "string" && body.country.trim() ? body.country.toUpperCase() : null;

  return {
    data: {
      name,
      description,
      country,
      start_date: start.value ?? null,
      end_date: end.value ?? null,
      status: status as CampaignInput["status"],
      qualification_event: qualificationEvent,
      reward_type: rewardType as CampaignInput["reward_type"],
      reward_amount: rewardAmount,
      reward_currency: rewardCurrency,
      max_reward_per_referral: maxReward.value ?? null,
      campaign_budget: budget.value ?? null,
      max_referrals: maxReferrals.value ?? null,
      eligible_plans: eligiblePlans as string[],
      terms,
    },
  };
}
