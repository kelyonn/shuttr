# Shuttr's rules

Ten rules the code comments refer to ("rule 2" and so on). They are the product's
constraints, written down so a change that breaks one is obviously a bug.

1. **No ads. Ever.** No ad SDKs, no subscriptions, no fake discounts, countdown timers or dark-pattern paywalls. CI fails the build if an ad SDK appears.
2. **Preview light, render heavy.** The live viewfinder gets a cheap approximation; the full look is rendered after capture. Never block the shutter on a full render.
3. **Every locked look is previewable**, just not saveable. Gating happens at save and export, never at preview.
4. **No real brand names or logos** (camera makers, film stocks) in the UI, asset names, store copy or user-visible strings. Internal comments may name a film stock to explain tuning intent.
5. **Video output is capped at 1080p; no 4K.** Photo output resolution is set per look: digicams were 3–5 MP.
6. **No backend and no accounts in v1.** Everything stays on the phone.
7. **A tuned look's parameters change only with its golden image**, and the commit says so.
8. **Billing and native video code (Kotlin, Swift) gets a plain-language summary** in its commit or pull request, so it can be reviewed by someone who did not write it.
9. **Nothing from the cut list:** manual ISO, white balance or focus, a crop and brightness editor, 4K, GIFs, folders, social integrations.
10. **`ffmpeg_kit_flutter` is retired.** Video goes through Media3 Transformer on Android and AVFoundation on iOS.
