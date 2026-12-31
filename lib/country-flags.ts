export function getCountryFlag(code: string) {
  const normalizedCode = code.toUpperCase();
  if (!/^[A-Z]{2}$/.test(normalizedCode)) return null;

  return String.fromCodePoint(
    ...Array.from(normalizedCode, (letter) => 0x1f1e6 + letter.charCodeAt(0) - 65)
  );
}
