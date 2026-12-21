Cashew - Wise (CashEW) is an open source fork of [Cashew](https://github.com/jameskokoska/Cashew) with every Cashew Pro feature unlocked, the Boho Glass / Boho Night design, Insights (month-to-date comparison, projections and undetected recurring payments), Quick Add (log a transaction by typing "250 taxi yesterday", or split it with "900 dinner @riya @aman"), Friends & splits (Splitwise-style shared expenses and balances, paid or requested with UPI), Trek & Travel trips with group trips (who owes whom, fewest payments to settle) and shareable trip summaries, copyable daily expense logs for one or all wallets, split payments across two wallets, captured UPI and bank payments with rules that set the category and wallet or add them automatically (Android), home screen widgets (Quick add, Today's spending, Trip, Friends balance), receipt attachments on the phone and automatic backups to Download/Cashew-Wise that also run in the background and can be password-protected. See the [README](https://github.com/Maaariyo/CashEW#readme) for details.

## Screenshots

<p>
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/widgets.jpg" width="420" alt="Home screen widgets, light and dark">
</p>
<p>
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/upi-request.jpg" width="200" alt="Ask a friend to pay with a UPI QR code">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/upi-pay.jpg" width="200" alt="Pay a friend with UPI">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/capture-rules.jpg" width="200" alt="Captured payments with rules and undo">
</p>
<p>
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/capture-rule.jpg" width="200" alt="A capture rule">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/backups-protected.jpg" width="200" alt="Password-protected automatic backups">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/group-trip.jpg" width="200" alt="Group trip: who pays whom">
</p>
<p>
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/trip-summary.jpg" width="200" alt="Shareable trip summary">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/captured-payments.jpg" width="200" alt="Captured UPI payments">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/split-payment.jpg" width="200" alt="Split payment">
</p>
<p>
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/daily-log-all.jpg" width="200" alt="Daily Log for all wallets">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/trip.jpg" width="200" alt="Trek & Travel">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/home.jpg" width="200" alt="Home">
</p>
<p>
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/quick-add.jpg" width="200" alt="Quick Add with a split">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/insights.jpg" width="200" alt="Insights">
<img src="https://raw.githubusercontent.com/Maaariyo/CashEW/{{TAG}}/docs/screenshots/app/friends.jpg" width="200" alt="Friends">
</p>

All of them in one image: `Cashew-Wise-…-screenshots.jpg` below.

## Which file to download

| File | For |
|---|---|
| `Cashew-Wise-…-arm64-v8a.apk` | Almost every Android phone from 2017 onwards. **Pick this one if unsure.** |
| `Cashew-Wise-…-armeabi-v7a.apk` | Older 32-bit phones |
| `Cashew-Wise-…-x86_64.apk` | Emulators and Chromebooks |
| `Cashew-Wise-…-universal.apk` | Any device (larger download) |
| `Cashew-Wise-…-ios-unsigned.ipa` | iPhone and iPad (iOS 13+), to sideload, see below |
| `SHA256SUMS.txt` | Checksums to verify the download |
| `Cashew-Wise-…-screenshots.jpg` | Screenshots of the app (not an install file) |

## Installing on Android

1. Download the APK on your phone and open it.
2. Allow your browser or file manager to install unknown apps when Android asks.
3. Google Play Protect may warn that the app is unknown; this is expected for apps installed outside the Play Store.

Cashew - Wise installs alongside the original Cashew (different app id). To move your data, use *Export Cashew Data File* in Cashew and *Import Cashew - Wise Data File* in Cashew - Wise (Settings → Import & Export). Between Cashew - Wise versions, use *Export Cashew - Wise Data File* before updating.

## Installing on iPhone or iPad

The IPA isn't signed: there's no App Store version and no Apple developer account behind it. To install it, sideload it with your own Apple ID using [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io) on a computer: they sign it for your device. With a free Apple ID the app must be refreshed every 7 days (AltStore can do this automatically); a paid Apple developer account removes that limit.

On iOS everything works except captured payments (iOS doesn't let apps read other apps' notifications) and automatic backups to Download (there is no shared Download folder): use *Export Cashew - Wise Data File* to back up.

## Known limitations

- Password-protected backups (`.cwbak`) can't be opened without the password; there is no recovery. After reinstalling, set the password again to keep new backups protected.
- UPI payments: the app opens your UPI app and asks you to confirm the payment went through (UPI apps don't report back). Some UPI apps refuse payments to a person started from another app; then pay in the UPI app and tap *Paid*.

- Unless the repository has a signing key configured, each release is signed with a different temporary key. A newer APK then won't install over an older one: back up (Settings → Backups → Automatic backups → *Back up now*, saved to Download/Cashew-Wise), uninstall, install the new version, then *Import Cashew - Wise Data File* and *Restore attachments*.
- Google sign-in (Drive backup and sync, attachments, Gmail scanning), Feedback and shared budgets need your own Google Cloud / Firebase setup ([docs/FIREBASE.md](https://github.com/Maaariyo/CashEW/blob/HEAD/docs/FIREBASE.md)), so these releases hide them. Local backups (*Export Cashew - Wise Data File*), CSV import and export work out of the box.
