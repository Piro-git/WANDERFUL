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

// The SDK may return “n/a” if price formatting fails. Accept localized digits.
function displayedPrice(value: unknown): string | undefined {
  const price = text(value)?.trim();
  return price && /\p{Nd}/u.test(price) ? price : undefined;
}

/** A host-supplied number (often a string on device), or undefined. */
function num(value: unknown): number | undefined {
  if (typeof value !== "number" && (typeof value !== "string" || value.trim() === "")) return undefined;
  const n = Number(value);
  return Number.isFinite(n) ? n : undefined;
}

/** The three outcomes under the hero, in the order of the user's pain: planning, fit, on the trail. */
const OUTCOMES = [
  { key: "request", Icon: RoutesIcon },
  { key: "fit", Icon: FitIcon },
  { key: "track", Icon: GuidanceIcon },
] as const;

type Notice = { tone: "info" | "problem"; message: string; missingPriceFor?: ProductReference };

export default function Index() {
  const { t, locale } = useTranslation();
  const { params, device } = useVariables();
  // With a large text size the fine print scrolls with the page, so the pinned CTA never fills the screen.
  const largeText = textScale(device) > LARGE_TEXT_SCALE;
  const { getProduct } = useProducts();
  const { purchase, isPurchasing } = usePurchase();
  const { restore, openUrl, requestCallback, close } = useActions();
  const { eligible } = useIntroductoryOffer();
  const haptics = useHaptics();
  // The SDK preloads paywalls hidden; the entrance waits for the paywall to be shown.
  const opened = useSuperwallSnapshot().paywall !== undefined;

  const [selected, setSelected] = React.useState<ProductReference>("annual");
  const [retrying, setRetrying] = React.useState(false);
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
  const annualPrice = displayedPrice(annual?.variables.price);
  const weeklyPrice = displayedPrice(weekly?.variables.price);
  const annualPerWeek = displayedPrice(annual?.variables.weeklyPrice);

  const trialDaysRaw = num(annual?.variables.trialPeriodDays);
  // A discounted introductory price can also have a duration. Only a
  // confirmed zero-cost period for an eligible customer is a free trial.
  const annualTrial = annualPrice && eligible === true &&
    num(annual?.variables.rawTrialPeriodPrice) === 0 &&
    trialDaysRaw !== undefined && Number.isInteger(trialDaysRaw) && trialDaysRaw > 0
    ? trialDaysRaw : undefined;
  const showTrial = selected === "annual" && annualTrial !== undefined;

  const savings = (() => {
    if (!annualPrice || !weeklyPrice) return undefined;
    const a = num(annual?.variables.rawPrice);
    const w = num(weekly?.variables.rawPrice);
    if (a === undefined || w === undefined || a <= 0 || w <= 0) return undefined;
    const ca = text(annual?.variables.currencyCode);
    const cw = text(weekly?.variables.currencyCode);
    if (!ca || !/^[A-Z]{3}$/.test(ca) || ca !== cw) return undefined;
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
  const showNotice = notice && (!notice.missingPriceFor || (notice.missingPriceFor === selected && !selectedPrice));
  const period = t(selected === "annual" ? "period.year" : "period.week");
  const cta = !selectedPrice
    ? t("cta.retry")
    : showTrial
      ? t(`cta.trial_${plural(annualTrial)}`, { days: annualTrial })
      : t(selected === "annual" ? "cta.annual" : "cta.weekly", { price: selectedPrice });
  const terms = selectedPrice
    ? [
        showTrial
          ? t(`legal.trial_${plural(annualTrial)}`, { days: annualTrial, price: selectedPrice, period })
          : t("legal.priced", { price: selectedPrice, period }),
        t("legal.renewal"),
      ].join(" ")
    : t("plans.retryHint");

  // Product data updates automatically. For a stalled request the native host
  // can register the same gated route again after this presentation closes.
  const retryPrices = async () => {
    if (retrying || isPurchasing) return;
    setRetrying(true);
    setNotice(undefined);
    try {
      const result = await requestCallback("wanderful_retry_prices");
      if (result.status === "success") {
        close();
        return;
      }
    } catch {
      // Older hosts may not have a retry callback.
    } finally {
      setRetrying(false);
    }
    setNotice({ tone: "problem", message: t("plans.reopen"), missingPriceFor: selected });
  };

  const choose = (reference: ProductReference) => {
    if (reference !== selected) haptics.selection();
    setSelected(reference);
  };

  const buy = async () => {
    if (!selectedPrice || retrying || isPurchasing) return;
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
          detail={annualPrice ? annualDetail : undefined}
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

      {showTrial && annualPrice ? (
        <ol className="timeline" aria-label={t("timeline.label")}>
          <li>{t("timeline.today")}</li>
          <li>
            {t("timeline.charge", { days: annualTrial, price: annualPrice })}
          </li>
        </ol>
      ) : null}

      {largeText ? <p className="legal">{terms}</p> : null}

      <div className="actions">
        {showNotice ? (
          <p className="notice" role="status" data-tone={notice.tone}>
            {notice.message}
          </p>
        ) : null}
        <button
          key={selectedPrice ? "purchase" : "retry"}
          type="button"
          className="button"
          disabled={retrying || isPurchasing}
          onClick={selectedPrice ? buy : retryPrices}
        >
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
