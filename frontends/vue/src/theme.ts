const storageKey = "oidc-demo-theme";

export function observeTheme(update: (dark: boolean) => void) {
  try {
    const saved = localStorage.getItem(storageKey);
    if (saved === "light" || saved === "dark") {
      document.documentElement.dataset["theme"] = saved;
    }
  } catch {
    // The system preference remains available if browser storage is blocked.
  }

  const preference = matchMedia("(prefers-color-scheme: dark)");
  const sync = () => {
    const theme = document.documentElement.dataset["theme"];
    update(theme ? theme === "dark" : preference.matches);
  };
  sync();
  preference.addEventListener("change", sync);
  return () => preference.removeEventListener("change", sync);
}

export function setTheme(dark: boolean) {
  const theme = dark ? "dark" : "light";
  document.documentElement.dataset["theme"] = theme;
  try {
    localStorage.setItem(storageKey, theme);
  } catch {
    // The selected theme still applies for this page.
  }
}
