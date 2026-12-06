import * as React from "react";
import {
  type ProductReference,
  useActions,
  useHaptics,
  useIntroductoryOffer,
  useProducts,
  usePurchase,
  useSuperwallSnapshot,
  useTranslation,
  useVariables,
} from "superwall/hooks";
import { FitIcon, GuidanceIcon, RoutesIcon } from "../components/icons";
import { PlanRow } from "../components/PlanRow";
import { RouteHero } from "../components/RouteHero";
import { isLoop, readRouteParams } from "../components/route-params";
import { LARGE_TEXT_SCALE, textScale } from "../components/text-scale";

const TERMS_URL = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/";
const PRIVACY_URL = { en: "https://getwanderful.app/privacy", de: "https://getwanderful.app/datenschutz" };

/** A host-supplied string worth showing, or undefined. */
function text(value: unknown): string | undefined {
  return typeof value === "string" && value.trim() !== "" ? value : undefined;
}

/** A host-supplied number (often a string on device), or undefined. */
function num(value: unknown): number | undefined {
  if (value === undefined || value === null || value === "") return undefined;
  const n = Number(value);
  return Number.isFinite(n) ? n : undefined;
}

/** The three outcomes under the hero, in the order of the user's pain: planning, fit, on the trail. */
const OUTCOMES = [
  { key: "minute", Icon: RoutesIcon },
  { key: "fit", Icon: FitIcon },
  { key: "track", Icon: GuidanceIcon },
] as const;

type Notice = { tone: "info" | "problem"; message: string };

export default function Index() {
  const { t, locale } = useTranslation();
  const { params, device } = useVariables();
  // With a large text size the fine print scrolls with the page, so the pinned CTA never fills the screen.
  const largeText = textScale(device) > LARGE_TEXT_SCALE;
  const { getProduct } = useProducts();
  const { purchase } = usePurchase();
  const { restore, openUrl } = useActions();
  const { eligible } = useIntroductoryOffer();
  const haptics = useHaptics();
  // The SDK preloads paywalls hidden; the entrance waits for the paywall to be shown.
  const opened = useSuperwallSnapshot().paywall !== undefined;

  const [selected, setSelected] = React.useState<ProductReference>("annual");
  const [notice, setNotice] = React.useState<Notice>();

  const lang = locale?.toLowerCase().startsWith("de") ? "de" : "en";
  const plural = React.useMemo(() => {
    try {
      const rules = new Intl.PluralRules(locale || "en");
      return (n: number) => (rules.select(n) === "one" ? "one" : "other");
    } catch {
      return (n: number) => (n === 1 ? "one" : "other");
    }
  }, [locale]);
  const format = React.useCallback(
    (value: number, digits: number) => {
      try {
        return new Intl.NumberFormat(locale || "en", { maximumFractionDigits: digits }).format(value);
      } catch {
        return String(Math.round(value * 10 ** digits) / 10 ** digits);
      }
    },
    [locale],
  );

  // ---- The user's route, from the placement params ----
  const route = readRouteParams(params as Record<string, unknown> | undefined);
  const loop = isLoop(route);
  const kindLabel = (() => {
    const kind = route.kind ?? (route.activity ? "any" : undefined);
    if (!kind) return undefined;
    return t(`route.${kind}.${route.activity ?? "any"}`);
  })();
  const stats = [
    route.distanceKm !== undefined ? t("stats.distance", { value: format(route.distanceKm, route.distanceKm < 100 ? 1 : 0) }) : undefined,
    route.ascentM !== undefined ? t("stats.ascent", { value: format(Math.round(route.ascentM), 0) }) : undefined,
    kindLabel,
  ].filter((part): part is string => part !== undefined);
  const personal = route.shape !== undefined || route.distanceKm !== undefined;

  // ---- Products: everything guarded, nothing invented ----
  const annual = getProduct("annual");
  const weekly = getProduct("weekly");
  const annualPrice = text(annual?.variables.price);
  const weeklyPrice = text(weekly?.variables.price);
  const annualPerWeek = text(annual?.variables.weeklyPrice);

  const trialDaysRaw = num(annual?.variables.trialPeriodDays);
  const trialDays = trialDaysRaw !== undefined && trialDaysRaw > 0 ? Math.round(trialDaysRaw) : undefined;
  // The store decides eligibility; until it answers, nothing promises a trial.
  const annualTrial = eligible === true ? trialDays : undefined;
  const showTrial = selected === "annual" && annualTrial !== undefined;

  const savings = (() => {
    const a = num(annual?.variables.rawPrice);
    const w = num(weekly?.variables.rawPrice);
    if (a === undefined || w === undefined || a <= 0 || w <= 0) return undefined;
    const ca = text(annual?.variables.currencyCode);
    const cw = text(weekly?.variables.currencyCode);
    if (ca && cw && ca !== cw) return undefined;
    const percent = Math.floor((1 - a / (w * 52)) * 100);
    return percent >= 1 && percent <= 99 ? percent : undefined;
  })();

  const annualDetail =
    annualTrial !== undefined
      ? annualPerWeek
        ? t(`plans.trialEquivalent_${plural(annualTrial)}`, { days: annualTrial, price: annualPerWeek })
        : t(`plans.trialOnly_${plural(annualTrial)}`, { days: annualTrial })
      : annualPerWeek
        ? t("plans.equivalent", { price: annualPerWeek })
        : undefined;

  // ---- CTA and the terms under it, for the selected plan ----
  const selectedPrice = selected === "annual" ? annualPrice : weeklyPrice;
  const period = t(selected === "annual" ? "period.year" : "period.week");
  const cta = showTrial
    ? t(`cta.trial_${plural(annualTrial)}`, { days: annualTrial })
    : selectedPrice
      ? t(selected === "annual" ? "cta.annual" : "cta.weekly", { price: selectedPrice })
      : t("cta.bare");
  const terms = [
    showTrial
      ? selectedPrice
        ? t(`legal.trial_${plural(annualTrial)}`, { days: annualTrial, price: selectedPrice, period })
        : t(`legal.trialUnpriced_${plural(annualTrial)}`, { days: annualTrial })
      : selectedPrice
        ? t("legal.priced", { price: selectedPrice, period })
        : undefined,
    t("legal.renewal"),
  ]
    .filter(Boolean)
    .join(" ");

  const choose = (reference: ProductReference) => {
    if (reference !== selected) haptics.selection();
    setSelected(reference);
  };

  const buy = async () => {
    haptics.light();
    setNotice(undefined);
    // Never a loading state: the store sheet is the feedback.
    const result = await purchase(selected);
    if (result.status === "completed") haptics.success(); // the SDK dismisses the paywall
    else if (result.status === "failed") {
      haptics.error();
      setNotice({ tone: "problem", message: t("purchase.failed") }); // iOS only; the button stays ready
    }
    // abandoned: the user closed the sheet; nothing changes, nothing is said
  };

  const restorePurchases = async () => {
    haptics.light();
    setNotice(undefined);
    // "Nothing to restore" and a store error both resolve `failed`; the copy covers both.
    const result = await restore();
    if (result.status === "restored") {
      haptics.success();
      setNotice({ tone: "info", message: t("restore.restored") });
    } else {
      setNotice({ tone: "problem", message: t("restore.failed") });
    }
  };

  const open = (url: string) => {
    haptics.light();
    openUrl(url);
  };

  return (
    <main className="page" data-open={opened || undefined}>
      <figure className="hero enter" data-personal={route.shape ? true : undefined}>
        <RouteHero shape={route.shape} loop={loop} label={t("hero.routeLabel")} />
        {stats.length > 0 ? <figcaption className="stats">{stats.join(" · ")}</figcaption> : null}
      </figure>

      <h1 className="headline enter">{t(personal ? "headline.route" : "headline.generic")}</h1>

      <ul className="outcomes">
        {OUTCOMES.map(({ key, Icon }) => (
          <li key={key} className="enter">
            <span className="outcome-icon">
              <Icon />
            </span>
            <span className="outcome-text">
              <strong className="outcome-title">{t(`outcomes.${key}.title`)}</strong>
              <span className="outcome-body">{t(`outcomes.${key}.body`)}</span>
            </span>
          </li>
        ))}
      </ul>

      <div className="plans" role="radiogroup" aria-label={t("plans.label")}>
        <PlanRow
          selected={selected === "annual"}
          label={t("plans.annual")}
          badge={savings !== undefined ? t("plans.save", { percent: savings }) : undefined}
          price={annualPrice ? t("plans.perYear", { price: annualPrice }) : t("plans.unpriced")}
          priced={annualPrice !== undefined}
          detail={annualDetail}
          onSelect={() => choose("annual")}
        />
        <PlanRow
          selected={selected === "weekly"}
          label={t("plans.weekly")}
          price={weeklyPrice ? t("plans.perWeek", { price: weeklyPrice }) : t("plans.unpriced")}
          priced={weeklyPrice !== undefined}
          onSelect={() => choose("weekly")}
        />
      </div>

      {showTrial ? (
        <ol className="timeline" aria-label={t("timeline.label")}>
          <li>{t("timeline.today")}</li>
          <li>
            {annualPrice
              ? t("timeline.charge", { days: annualTrial, price: annualPrice })
              : t("timeline.chargeBare", { days: annualTrial })}
          </li>
        </ol>
      ) : null}

      {largeText ? <p className="legal">{terms}</p> : null}

      <div className="actions">
        {notice ? (
          <p className="notice" role="status" data-tone={notice.tone}>
            {notice.message}
          </p>
        ) : null}
        <button type="button" className="button" onClick={buy}>
          {cta}
        </button>
        {largeText ? null : <p className="legal">{terms}</p>}
        <nav className="links">
          <button type="button" className="link" onClick={restorePurchases}>
            {t("links.restore")}
          </button>
          <button type="button" className="link" onClick={() => open(TERMS_URL)}>
            {t("links.terms")}
          </button>
          <button type="button" className="link" onClick={() => open(PRIVACY_URL[lang])}>
            {t("links.privacy")}
          </button>
        </nav>
      </div>
    </main>
  );
}
