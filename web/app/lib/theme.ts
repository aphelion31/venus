export type ThemeMode = "light" | "dark";

const KEY = "venus.theme";

export function getTheme(): ThemeMode {
  if (typeof document === "undefined") return "light";
  return document.documentElement.classList.contains("dark") ? "dark" : "light";
}

export function setTheme(mode: ThemeMode) {
  if (typeof document === "undefined") return;
  localStorage.setItem(KEY, mode);
  if (mode === "dark") {
    document.documentElement.classList.add("dark");
    document.documentElement.style.colorScheme = "dark";
  } else {
    document.documentElement.classList.remove("dark");
    document.documentElement.style.colorScheme = "light";
  }
}

export function toggleTheme(): ThemeMode {
  const next: ThemeMode = getTheme() === "dark" ? "light" : "dark";
  setTheme(next);
  return next;
}

export function initTheme() {
  const params = new URLSearchParams(window.location.search);
  const queryTheme = params.get("theme");
  if (queryTheme === "dark" || queryTheme === "light") {
    setTheme(queryTheme);
    return;
  }
  const saved = localStorage.getItem(KEY);
  setTheme(saved === "dark" ? "dark" : "light");
}
