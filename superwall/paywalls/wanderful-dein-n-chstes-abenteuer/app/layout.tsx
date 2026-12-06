import * as React from "react";
import type { PropsWithChildren } from "react";
import { useActions, useHaptics, useTranslation, useVariables } from "superwall/hooks";
import { CloseIcon } from "../components/icons";
import { textScale } from "../components/text-scale";
import "./theme.css";

export default function Layout({ children }: PropsWithChildren) {
  const { close } = useActions();
  const { t } = useTranslation();
  const haptics = useHaptics();
  const { device } = useVariables();

  // A web view ignores the user's text size; the host reports it as fontScale (1 = default).
  const scale = textScale(device);
  React.useEffect(() => {
    document.documentElement.style.setProperty("--text-scale", String(scale));
  }, [scale]);

  return (
    <div className="shell">
      {/* Visible from the first frame: leaving is always one tap away. */}
      <button
        type="button"
        className="close"
        aria-label={t("close")}
        onClick={() => {
          haptics.light();
          close();
        }}
      >
        <CloseIcon />
      </button>
      {children}
    </div>
  );
}
