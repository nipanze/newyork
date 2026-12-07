import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";

export type MonthlyMarketerActivityPoint = {
  month: string;
  label: string;
  referrals: number;
  rewards: number;
};

export function MonthlyMarketerActivity({ points }: { points: MonthlyMarketerActivityPoint[] }) {
  const max = Math.max(1, ...points.flatMap((point) => [point.referrals, point.rewards]));

  return (
    <Card>
      <CardHeader>
        <CardTitle>Referrals and rewards over time</CardTitle>
      </CardHeader>
      <CardContent className="pt-0">
        <div className="mb-3 flex gap-4 text-xs text-ink-600">
          <span><span className="mr-1 inline-block h-2 w-2 rounded-sm bg-teal-confirm" />Referrals</span>
          <span><span className="mr-1 inline-block h-2 w-2 rounded-sm bg-amber-signal" />Rewards</span>
        </div>
        <div className="grid grid-cols-6 gap-3">
          {points.map((point) => (
            <div key={point.month} className="min-w-0">
              <div className="flex h-32 items-end justify-center gap-1 border-b border-paper-300 px-1">
                <div
                  title={`${point.referrals} referrals`}
                  className="w-4 rounded-t bg-teal-confirm"
                  style={{ height: `${Math.max(point.referrals ? 6 : 0, (point.referrals / max) * 100)}%` }}
                />
                <div
                  title={`${point.rewards} rewards`}
                  className="w-4 rounded-t bg-amber-signal"
                  style={{ height: `${Math.max(point.rewards ? 6 : 0, (point.rewards / max) * 100)}%` }}
                />
              </div>
              <p className="mt-2 truncate text-center text-[11px] text-ink-500">{point.label}</p>
              <p className="text-center text-[10px] text-ink-400">{point.referrals} / {point.rewards}</p>
            </div>
          ))}
        </div>
        {!points.length ? <p className="py-8 text-center text-sm text-ink-500">No recent activity.</p> : null}
      </CardContent>
    </Card>
  );
}
