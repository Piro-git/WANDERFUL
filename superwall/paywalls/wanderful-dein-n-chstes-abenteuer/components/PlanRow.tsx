import type { ReactNode } from "react";

type Props = {
  selected: boolean;
  label: string;
  badge?: string;
  price: string;
  priced: boolean;
  detail?: string;
  onSelect: () => void;
};

/**
 * One plan as a radio row. The billed price is the strongest text in the row
 * (App Review 3.1.2); the per-week equivalent and the trial sit underneath,
 * smaller. Selection swaps colour instantly and cross-fades the ring layer.
 */
export function PlanRow({ selected, label, badge, price, priced, detail, onSelect }: Props): ReactNode {
  return (
    <button type="button" role="radio" aria-checked={selected} className="plan" data-selected={selected || undefined} onClick={onSelect}>
      <span className="plan-ring" aria-hidden="true" />
      <span className="plan-radio" aria-hidden="true">
        <span className="plan-radio-dot" />
      </span>
      <span className="plan-body">
        {/* The price wraps under the label when a long price or a large text size leaves no room beside it. */}
        <span className="plan-top">
          <span className="plan-head">
            <span className="plan-label">{label}</span>
            {badge ? <span className="plan-badge">{badge}</span> : null}
          </span>
          <span className="plan-price" data-unpriced={priced ? undefined : true}>
            {price}
          </span>
        </span>
        {detail ? <span className="plan-detail">{detail}</span> : null}
      </span>
    </button>
  );
}
