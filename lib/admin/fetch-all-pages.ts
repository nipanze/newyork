export async function fetchAllPages<T>(
  loadPage: (
    start: number,
    end: number
  ) => PromiseLike<{ data: T[] | null; error: { message: string } | null }>
) {
  const rows: T[] = [];

  for (let start = 0; ; start += 1000) {
    const { data, error } = await loadPage(start, start + 999);
    if (error) throw error;

    const pageRows = data ?? [];
    rows.push(...pageRows);
    if (pageRows.length < 1000) return rows;
  }
}
