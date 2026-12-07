export type SettingValueType = "string" | "number" | "boolean" | "json";

export function validateSettingValue(type: SettingValueType, value: string) {
  if (type === "number" && (value.trim() === "" || !Number.isFinite(Number(value)))) {
    return "Enter a valid number.";
  }
  if (type === "boolean" && value !== "true" && value !== "false") {
    return "Choose true or false.";
  }
  if (type === "json") {
    try {
      JSON.parse(value);
    } catch {
      return "Enter valid JSON.";
    }
  }
  return null;
}
