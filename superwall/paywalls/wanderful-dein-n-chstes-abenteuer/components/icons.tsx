/* Small line icons in the SF Symbols manner: 24px grid, 1.8 stroke, round ends. Decorative only. */

const common = {
  viewBox: "0 0 24 24",
  width: 22,
  height: 22,
  fill: "none",
  stroke: "currentColor",
  strokeWidth: 1.8,
  strokeLinecap: "round" as const,
  strokeLinejoin: "round" as const,
  "aria-hidden": true,
};

/** A route between two pins, with a spark: routes planned for you. */
export function RoutesIcon() {
  return (
    <svg {...common}>
      <circle cx="6" cy="18" r="2" />
      <path d="M8 18h6.5a3.5 3.5 0 0 0 0-7h-5a3.5 3.5 0 0 1 0-7H13" />
      <path d="M18.5 2.5v4M16.5 4.5h4" />
    </svg>
  );
}

/** A navigation arrow over a closed padlock: guidance while the screen is locked. */
export function GuidanceIcon() {
  return (
    <svg {...common}>
      <path d="M11 3 17 16.5l-6-3-6 3z" />
      <rect x="14.5" y="16" width="7" height="5.5" rx="1.3" />
      <path d="M16.2 16v-1.3a1.8 1.8 0 0 1 3.6 0V16" />
    </svg>
  );
}

/** A tent under a moon: nights on the trail. */
export function MultiDayIcon() {
  return (
    <svg {...common}>
      <path d="M3 20 11 7l8 13H3Z" />
      <path d="M11 20v-5.5L8.5 20M11 14.5l2.5 5.5" />
      <path d="M17.5 3.5a3 3 0 1 0 3 4 2.5 2.5 0 0 1-3-4Z" />
    </svg>
  );
}

export function CloseIcon() {
  return (
    <svg viewBox="0 0 16 16" width="15" height="15" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" aria-hidden="true">
      <path d="M3.5 3.5 12.5 12.5M12.5 3.5 3.5 12.5" />
    </svg>
  );
}
