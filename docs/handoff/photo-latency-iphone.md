# Photo latency iPhone update

- Source: `main` merge `5a526e32d4c9cd0bccae8972de774613c3336b31`, containing PR [#16](https://github.com/Piro-git/WANDERFUL/pull/16), reviewed head `c137000bd6f6b42f16f7f40b40c92dc15322a8ec`. The merge tree matches the reviewed head.
- User authorized another review, merge and installation on their paired iPhone. Re-review found no blocking source issues; all four PR checks passed. The prior 36 focused loader/cache tests and targeted UI evidence are described in `photo-first-image-latency.md`; they were not rerun during installation. Full-suite and live-network performance remain unverified.
- Signed Debug device build succeeded from the merged source, with the existing personal test configuration and entitlement override. Strict code-signature verification passed. No credentials or signing material were published.
- Installed in place under `com.piroscheibe.wanderful.local`, display name **Wanderful Local**, version **1.0**, build **16**. Device app inventory independently confirms build 16. No uninstall or data reset was performed.
- Built executable SHA-256: `63c130f7f202eca31fa22ae229ce079f1500d80b4dc56c344cbeb1a9a6ac5cb3`.
- Final launch attempt was rejected by iOS because the device was locked. Installation is complete; successful startup and real-device photo latency have not yet been verified. Next: unlock the phone, launch normally, then compare photo loading under real network conditions.
- Receipt branch: `codex/photo-latency-iphone-20261111`. No app source changes or manual backend deployment were made for installation.
