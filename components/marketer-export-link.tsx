import Link from "next/link";

export function MarketerExportLink({
  type,
  filters,
}: {
  type: "referrals" | "rewards";
  filters: Record<string, string>;
}) {
  const params = new URLSearchParams({ type });
  for (const [key, value] of Object.entries(filters)) {
    if (value) params.set(key, value);
  }

  return (
    <Link
      href={`/api/admin/marketers/export?${params.toString()}`}
      className="inline-flex h-9 items-center rounded-md border border-paper-300 px-3 text-sm font-medium text-ink-700 hover:bg-paper-100"
    >
      Export CSV
    </Link>
  );
}
