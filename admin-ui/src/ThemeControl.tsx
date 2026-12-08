import { useState, type ReactNode } from "react";

type Theme = "light" | "dark" | "system";
const storageKey = "indooro-theme";
const validTheme = (value: unknown): value is Theme => value === "light" || value === "dark" || value === "system";

function applyTheme(theme: Theme) {
  if (theme === "system") document.documentElement.removeAttribute("data-theme");
  else document.documentElement.dataset.theme = theme;
}

// Run before React mounts. CSS handles live OS preference changes in System mode.
export function initializeTheme(): Theme {
  let theme: Theme = "system";
  try {
    const stored = localStorage.getItem(storageKey);
    if (validTheme(stored)) theme = stored;
  } catch { /* Storage can be unavailable in private or embedded contexts. */ }
  applyTheme(theme);
  return theme;
}

const OPTIONS: { value: Theme; label: string; icon: ReactNode }[] = [
  { value: "light", label: "Hell", icon: <><circle cx="12" cy="12" r="4" /><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5" /></> },
  { value: "dark", label: "Dunkel", icon: <path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5Z" /> },
  { value: "system", label: "System", icon: <><rect x="3" y="4" width="18" height="12" rx="2" /><path d="M8 20h8m-4-4v4" /></> },
];

/** Compact icon switch: three toggle buttons in one pill, no visible label. */
export function ThemeControl() {
  const [theme, setTheme] = useState<Theme>(() => {
    const value = document.documentElement.dataset.theme;
    return validTheme(value) ? value : "system";
  });
  const choose = (value: Theme) => {
    setTheme(value);
    applyTheme(value);
    try { localStorage.setItem(storageKey, value); } catch { /* The selection still works without persistence. */ }
  };
  return <div className="theme-control" role="group" aria-label="Darstellung">
    {OPTIONS.map(({ value, label, icon }) => <button key={value} type="button" aria-pressed={theme === value}
      aria-label={label} title={`Darstellung: ${label}`} onClick={() => choose(value)}>
      <svg aria-hidden="true" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">{icon}</svg>
    </button>)}
  </div>;
}
