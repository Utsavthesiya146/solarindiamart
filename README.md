# Solar India Mart — Android & iOS Flutter App

Fully synced mobile app for **https://solarindiamart.com/** built with Flutter.

- **Bundle ID / Package Name:** `com.solarindiamart.app`
- **App Name:** `Solar India Mart`
- **Version:** `1.0.1+2`

## Features
- Fully synced with `https://solarindiamart.com/`
- Website footer removed (`#siteFooter`, `.sf-footer`, etc.) with proper bottom nav spacing
- Permanent login persistence (`Remember me` auto-checked + encrypted cookie storage + native Android `CookieManager.flush()`)
- Smooth loading bar, offline retry screen, external links (`tel:`, `mailto:`, `whatsapp:`, `upi:`), and image upload support

## Automatic iOS Build → TestFlight (GitHub Actions)
Workflow: `.github/workflows/ios_testflight.yml`

Required GitHub Repository Secrets (`Settings → Secrets and variables → Actions`):
1. `ASC_KEY_ID` — App Store Connect API Key ID
2. `ASC_ISSUER_ID` — App Store Connect Issuer ID
3. `ASC_PRIVATE_KEY` — Full contents of your `AuthKey_XXXXXX.p8` file
4. `APPLE_TEAM_ID` — 10-character Apple Developer Team ID

Push to `main` (or run manually from **Actions → iOS Build & Upload to TestFlight → Run workflow**) to automatically archive, sign, and upload the `.ipa` to **App Store Connect → TestFlight**.
