// Deutscher Katalog. Preise stehen nie hier, sie kommen vom Store ({price}).
export default {
  close: "Schließen",
  hero: {
    routeLabel: "Der Verlauf deiner Route",
  },
  stats: {
    distance: "{value} km",
    ascent: "{value} m ↑",
  },
  route: {
    loop: {
      hiking: "Rundwanderung",
      trailRunning: "Trailrun-Runde",
      biking: "Radrunde",
      any: "Rundtour",
    },
    pointToPoint: {
      hiking: "Streckenwanderung",
      trailRunning: "Trailrun-Strecke",
      biking: "Radstrecke",
      any: "Strecke",
    },
    multiDay: {
      hiking: "Mehrtägige Wanderung",
      trailRunning: "Mehrtägiger Trailrun",
      biking: "Mehrtägige Radtour",
      any: "Mehrtägige Tour",
    },
    any: {
      hiking: "Wanderung",
      trailRunning: "Trailrun",
      biking: "Radtour",
    },
  },
  headline: {
    route: "Öffne deine Route – und alle weiteren",
    generic: "Mehr Routen öffnen mit Premium",
  },
  outcomes: {
    minute: {
      title: "Dein Abenteuer, in einer Minute geplant",
      body: "Ein Satz statt eines Abends voller Recherche.",
    },
    fit: {
      title: "Routen, die zu dir passen",
      body: "Deine Distanz, dein Anstieg – kein Nachbauen.",
    },
    track: {
      title: "Auf Kurs, das Handy in der Tasche",
      body: "Routenführung auch bei gesperrtem Bildschirm.",
    },
  },
  plans: {
    label: "Tarif wählen",
    annual: "Jährlich",
    weekly: "Wöchentlich",
    perYear: "{price} / Jahr",
    perWeek: "{price} / Woche",
    unpriced: "Preis im App Store",
    trialEquivalent_one: "{days} Tag kostenlos · ≈ {price}/Woche",
    trialEquivalent_other: "{days} Tage kostenlos · ≈ {price}/Woche",
    trialOnly_one: "{days} Tag kostenlos",
    trialOnly_other: "{days} Tage kostenlos",
    equivalent: "≈ {price}/Woche",
    save: "{percent} % sparen",
  },
  timeline: {
    label: "So funktioniert der kostenlose Test",
    today: "Heute – voller Zugriff, keine Zahlung",
    charge: "Tag {days} – erste Abbuchung von {price}",
    chargeBare: "Tag {days} – erste Abbuchung",
  },
  cta: {
    trial_one: "{days} Tag kostenlos testen",
    trial_other: "{days} Tage kostenlos testen",
    annual: "Weiter · {price} / Jahr",
    weekly: "Weiter · {price} / Woche",
    bare: "Weiter",
  },
  legal: {
    trial_one: "{days} Tag kostenlos, danach {price}/{period}.",
    trial_other: "{days} Tage kostenlos, danach {price}/{period}.",
    trialUnpriced_one: "{days} Tag kostenlos.",
    trialUnpriced_other: "{days} Tage kostenlos.",
    priced: "{price}/{period}.",
    renewal:
      "Verlängert sich automatisch, bis du kündigst. Kündige mindestens 24 Stunden vor Ende des Zeitraums in den Einstellungen deines Apple Accounts. Die Zahlung wird deinem Apple Account belastet.",
  },
  period: {
    year: "Jahr",
    week: "Woche",
  },
  links: {
    restore: "Wiederherstellen",
    terms: "Bedingungen",
    privacy: "Datenschutz",
  },
  purchase: {
    failed: "Der Kauf hat nicht geklappt. Versuch es noch einmal.",
  },
  restore: {
    restored: "Käufe wiederhergestellt.",
    failed: "Kein Kauf zum Wiederherstellen gefunden, oder der App Store hat nicht geantwortet. Versuch es noch einmal.",
  },
} as const;
