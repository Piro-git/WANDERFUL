# SEO skills: source and limits

`seo-audit` (2.3.1) and `ai-seo` (2.14.2) come from https://github.com/coreyhaines31/marketingskills, commit 90606af73c0848bc7d86e011a2e305c83961e0b3, copied 20 December 2026. MIT License, Copyright (c) 2025 Corey Haines (`LICENSE` in each folder). The copied files are unchanged.

Only the files we need were copied, after reading them. Left out: local SEO, LinkedIn, YouTube, shopping agents, OKF, vendor-choice references and the evals. Links to those files lead nowhere on purpose. Do not download them.

- `docs/seo/PLAYBOOK.md` wins wherever it differs. The section "Skills" there names the known conflicts.
- Never update or add a skill automatically. A new version is read in full first and then copied with its commit noted here.
- `ai-seo/scripts/check-ai-crawlers.mjs` only reads robots.txt. Do not use `--probe`: it sends requests that pose as other crawlers.
