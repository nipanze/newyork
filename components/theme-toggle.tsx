"use client";

import { Moon, Sun } from "lucide-react";

export function ThemeToggle() {
  function toggleTheme() {
    const root = document.documentElement;
    const theme = root.dataset.theme === "light" ? "dark" : "light";

    root.dataset.theme = theme;
    document.cookie = `newyork-theme=${theme}; Path=/; Max-Age=31536000; SameSite=Lax`;
  }

  return (
    <button
      type="button"
      onClick={toggleTheme}
      aria-label="Toggle color theme"
      title="Toggle color theme"
      className="inline-flex h-8 w-8 items-center justify-center rounded-md text-ink-600 transition-colors hover:bg-paper-200 hover:text-ink-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ink-700"
    >
      <Sun aria-hidden="true" className="theme-toggle-light h-4 w-4" />
      <Moon aria-hidden="true" className="theme-toggle-dark h-4 w-4" />
    </button>
  );
}
