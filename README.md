# Solar India Mart — Android & iOS Flutter App

Fully synced mobile app for **https://solarindiamart.com/** built with Flutter.

- **Bundle ID / Package Name:** `com.solarindiamart.app`
- **Apple Team ID:** `VX698YBG86` (`Harri Kumar`)
- **Provisioning Profile:** `Solar India Mart` (`71658796-c214-44d4-863d-2a3595b2cc0d`)
- **Version:** `1.0.1+2`

## Automatic iOS Build → TestFlight (GitHub Actions)
Workflow: `.github/workflows/ios_testflight.yml` (manual signing with `.p12` + `.mobileprovision`, upload with `.p8`).

Required GitHub Repository Secrets (`Settings → Secrets and variables → Actions`):
1. `BUILD_CERTIFICATE_BASE64` — Base64 of your `.p12` distribution certificate (same as `jobsinap`)
2. `P12_PASSWORD` — Password of your `.p12` certificate
3. `BUILD_PROVISION_PROFILE_BASE64` — Base64 of `Solar_India_Mart.mobileprovision`
4. `ASC_KEY_ID` — App Store Connect API Key ID (same `.p8` as `jobsinap`)
5. `ASC_ISSUER_ID` — App Store Connect Issuer ID
6. `ASC_PRIVATE_KEY` — Full `.p8` file contents (or Base64 of `.p8`)

Push to `main` or run manually from **Actions → iOS Build & Upload to TestFlight → Run workflow**.
