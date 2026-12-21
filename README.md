<h1 align="center">Cashew - Wise</h1>

<p align="center"><i>CashEW on GitHub</i></p>

<p align="center">
  A community fork of <a href="https://github.com/jameskokoska/Cashew">Cashew</a>, the open source budget tracker,
  with every <b>Cashew Pro</b> feature unlocked and no in-app purchases.
</p>

---

CashEW is built on the work of [James Kokoska](https://github.com/jameskokoska), the author of Cashew.
Cashew is licensed under the GNU GPL v3, and so is this fork. The full upstream history is kept in this
repository, and the original README is in [`docs/UPSTREAM_README.md`](docs/UPSTREAM_README.md).

If you find the app useful, consider supporting the original developer by buying Cashew Pro on
[Google Play](https://play.google.com/store/apps/details?id=com.budget.tracker_app) or the
[App Store](https://apps.apple.com/us/app/cashew-expense-budget-tracker/id6463662930).

<p align="center">
  <img src="docs/screenshots/app/home.jpg" width="200" alt="Home">
  <img src="docs/screenshots/app/group-trip.jpg" width="200" alt="Group trip: who pays whom">
  <img src="docs/screenshots/app/upi-request.jpg" width="200" alt="Ask a friend to pay with a UPI QR code">
  <img src="docs/screenshots/app/capture-rules.jpg" width="200" alt="Captured payments with rules">
</p>
<p align="center"><a href="docs/screenshots/app/Cashew-Wise-screenshots.jpg">All screenshots</a></p>

## What is different from Cashew

| | Cashew | CashEW |
|---|---|---|
| Multiple budgets | Pro | Free |
| Multiple goals and long term loans | Pro | Free |
| Past budget periods / budget history | Pro | Free |
| All-time spending history graph on wallets | Pro | Free |
| Custom colour picker | Pro | Free |
| "Upgrade" screen after adding transactions | Yes | No |
| Google Play Billing / StoreKit | Yes | Removed |
| Backend | Developer's Firebase project | None by default, bring your own |
| Android application id | `com.budget.tracker_app` | `io.github.maaariyo.cashewew` |

Everything else (transactions, subscriptions, debts and credits, multiple currencies and wallets,
category limits, CSV and Google Sheets import, notifications, home screen widgets, biometric lock,
Material You theming, app links) is unchanged upstream code.

The different application id means CashEW installs alongside Cashew. To move your data, use
*Export Cashew Data File* (Settings → Import & Export) in Cashew, then *Import Cashew - Wise Data File* in Cashew - Wise.

## Skins and the Boho Glass design

The look of CashEW comes from a **skin**, picked in *Settings → Skin*. Skins are separate modules
on top of the app, not part of its core: switching skins only changes colours and surfaces, never
your data or the app's state. Two skins ship today:

- **Cashew**: the original Cashew design, exactly as upstream.
- **Boho Glass** (default), in two halves that follow the system or in-app light/dark setting:

  - **Light: Boho Glass.** An earthy bohemian palette (terracotta, mustard, sage, dusty rose, cream),
    hand-drawn line art (rainbow arches, sun, leaves, mandala dots) painted behind every page,
    frosted-glass cards, app bars, date headers and navigation bar, and headings set in
    [Fraunces](https://github.com/undercasetype/Fraunces) (SIL Open Font License) with its soft
    axis turned up.
  - **Dark: Boho Night.** Soft-UI neumorphism: one flat charcoal surface, cards raised out of it
    with a paired highlight and shadow, list rows flat on the surface, and a glowing ember accent
    (FAB, selected tab, amounts). Budget colours are kept but toned down to a tint, and headings
    use the regular app font.

| Light | Light | Dark | Dark |
|---|---|---|---|
| ![](docs/screenshots/home-light.jpg) | ![](docs/screenshots/transactions-light.jpg) | ![](docs/screenshots/night-home.jpg) | ![](docs/screenshots/night-transactions.jpg) |

- With *Battery Saver* on, Boho Glass keeps its palette but skips blur and the decorated backdrop.
- Skins live in `budget/lib/skins/`. To add one, implement the `AppSkin` interface and register
  it; see [`docs/SKINS.md`](docs/SKINS.md).

## Insights

*More Actions → Insights*, inspired by Copilot, Monarch and Rocket Money. Cashew already shows
*what* you spent; Insights shows what changed and what's coming:

- **This month**: spending from the 1st until today, compared with the same point last month (a fair
  comparison mid-month), plus a projection of the month's total at the current pace. Subscriptions
  and unusually large one-off purchases (rent, a laptop, flights: at least 8× your typical spend and
  above the 95th percentile of earlier months) are counted once instead of being multiplied out, so
  paying rent on the 1st doesn't project a 30× month.
- **Biggest changes**: the categories that went up or down most against the same point last month.
- **Looks recurring**: payments with the same title, a steady amount and a weekly, fortnightly or
  monthly rhythm that aren't tracked as subscriptions yet. *Track* opens a subscription pre-filled
  with the latest amount and the next expected date, so it shows up in Subscriptions and reminders.
- **Where it went**: top payees this month, by title.
- **Spending by weekday**: average spend per weekday over the last 8 weeks.

Amounts are converted to your primary currency. Transfers, balance corrections, loans and unpaid
upcoming transactions don't count as spending.

## Quick Add

*More Actions → Quick Add*, inspired by Spendee, Monefy and Walnut: log a transaction by typing one
line. A preview shows exactly what will be saved.

| You type | You get |
|---|---|
| `250 taxi` | Expense of 250, "Taxi", today |
| `+50000 salary` | Income (a `+`, or words like salary, refund, cashback) |
| `1.2k groceries yesterday` | 1,200, yesterday |
| `450 dinner on friday` | The most recent Friday (`last friday` for the week before) |
| `1,299 shoes 12 nov` | 12 November; dates in the future mean last year |
| `60 tea on 5th`, `300 cab 3 days ago` | Day of this month, or days back |
| `80 coffee #dining` | Category Dining |
| `900 dinner with @riya and @aman` | Split equally between you, Riya and Aman, you paid (see Friends) |
| `@riya paid 900 for dinner`, `900 dinner paid by @riya` | The same, but Riya paid, so you owe Riya your share |

Amounts can include ₹, $, €, £, "rs" or "/-". Without a `#category`, Quick Add uses the category of
titles you've used before (the same learning Cashew uses when you type a title) and otherwise asks
when you add it. It uses your selected wallet and adds expenses to the active Trek & Travel trip.
The field stays open so you can log several in a row.

`@names` match your friends by full name (`@Riya_Sharma`) or by a first name only one friend has.
Unknown or ambiguous names are blocked, never guessed or created, so a typo can't put money on the
wrong person. Splits are saved exactly like *Friends → Add expense*.

| Insights | Looks recurring | Quick Add | Dark |
|---|---|---|---|
| ![](docs/screenshots/insights.jpg) | ![](docs/screenshots/insights-recurring.jpg) | ![](docs/screenshots/quick-add.jpg) | ![](docs/screenshots/night-insights.jpg) |

## Friends & splits

*More Actions → Friends*, Splitwise-style shared expenses, built clean-room from Splitwise's public
behaviour (no Splitwise code). It runs on Cashew's own per-person long-term loans, so it needs no
database change and everything stays connected.

- **Friends** with a running balance each ("owes you", "you owe", "settled up") and an overall
  "You are owed / You owe" summary.
- **Add expense**: description, amount, who paid (you or a friend), who it's split between, and how:
  **equally, exact amounts, percentages or shares**. Shares are cent-exact (leftover cents are
  assigned deterministically) and the preview shows who owes whom before you save. Each split method
  keeps its own numbers, so switching from exact amounts to percentages starts blank instead of
  reading 60 as 60%; a blank shares box counts as 1 share.
- **What gets recorded:** your own share is a normal expense (it counts in budgets, Insights and the
  active trip). What a friend owes you, or what you owe a friend who paid, is linked to that friend's
  loan, which budgets and Insights don't count as your spending, exactly like Cashew's loans.
- **Settle up** records a repayment either way as a balance correction linked to the friend, so it's
  neither income nor spending.
- **Connected:** friends are Cashew per-person loans, so they also appear under *Loans → Long Term*
  (and the Bill Splitter's names). Each friend page has their full activity and a link to the loan.

Only balances that involve you are tracked: if a friend pays for something you're not part of,
nothing changes for you. Debt simplification between other people isn't needed for that reason.

### Paying with UPI

When your primary wallet is in rupees, *Settle up* can pay through UPI:

- **Pay with UPI** opens Google Pay, PhonePe, Paytm, BHIM or any UPI app with the friend's UPI ID,
  the amount and a note filled in (a standard `upi://pay` link). Back in the app, it asks whether
  the payment went through, and records the repayment only when you say yes: a UPI app doesn't
  report the result back to other apps.
- **Ask to pay with UPI** shows a UPI QR code for your UPI ID with the amount, to scan on the spot,
  and *Share request* sends it with a message ("please pay me ₹600 for…") to WhatsApp or anywhere.
- A friend's UPI ID is added on their page (or asked for the first time you pay them); yours is the
  QR icon on the Friends page. Both are kept in the app's settings, so in backups.
- On a group trip, *Pay* and *Ask* do the same for each payment in the settle plan.

Some UPI apps refuse payments to a person (not a shop) started from another app, for fraud
protection; then pay from the UPI app directly and tap *Paid*.

| Pay with UPI | Ask to pay (QR) |
|---|---|
| <img src="docs/screenshots/app/upi-pay.jpg" width="240"> | <img src="docs/screenshots/app/upi-request.jpg" width="240"> |

| Friends | Add expense | Friend | In Cashew's Loans |
|---|---|---|---|
| ![](docs/screenshots/friends.jpg) | ![](docs/screenshots/split-expense.jpg) | ![](docs/screenshots/friend-page.jpg) | ![](docs/screenshots/friends-in-loans.jpg) |

## Trek & Travel

*More Actions → Trek & Travel.* A trip has its own book of expenses, but every transaction in it is a
normal transaction, so it still shows up in your wallets, the transactions list and your other budgets.

- **Plan a trip** with a name, dates and a trip budget, or turn an existing "added transactions only"
  budget into a trip.
- While a trip is **active**, new expenses dated within the trip (Add Transaction, Quick Add and
  splits) go on it automatically; change the budget chip to opt out. A trip planned ahead starts
  collecting on its first day, and a back-dated expense isn't put on it. Switching the transaction
  to income, a loan or a subscription, or to a date outside the trip, takes the automatically
  picked trip off again. It stops after the trip's end date; *Pause* stops it earlier.
- Each trip shows Cashew's budget card (tap it for categories, history and spending graphs) and has
  its own **Daily log**.
- Under the hood a trip is a budget that only counts transactions added to it. The list of trips is
  kept in settings, which are stored in the database and included in backups, so there is no
  database schema change.

## Daily Log

*More Actions → Daily Log* (all expenses) or *Daily log* on a trip (only that trip's expenses).
There is one log per wallet, and one block per day with logged expenses. Each block has a
copy button, and *Copy all* / *Export* give every day of the wallet as text (oldest first, days
separated by a blank line):

```
16 ..... October .... Friday
.
.
.
250 ..... Taxi to airport
1200.50 ..... Hotel

Balance ..... 8549.50
```

- Amounts are plain numbers: no currency sign or thousands separators. Whole amounts have no
  decimals, others use the wallet's decimals.
- An activity's name is the transaction title, or its category if the title is empty.
- Transfers and balance corrections are not listed as activities. Income isn't either, but both
  count towards the balance.
- **Balance** is the wallet's balance at the end of that day, including everything in the wallet
  (also outside the trip). Only paid transactions count, as in the rest of the app.
- **One wallet or all wallets:** with more than one wallet, an *All wallets* choice puts every
  wallet in one log, converted to your primary currency, with the balance of all wallets together.
  The choice is remembered. A [split payment](#split-payments) shows as one line there, and as each
  wallet's own part in that wallet's log.

| Trek & Travel | Trip daily log | Daily Log |
|---|---|---|
| ![](docs/screenshots/trek-travel.jpg) | ![](docs/screenshots/trip-daily-log.jpg) | ![](docs/screenshots/daily-log.jpg) |

## Split payments

*Wallets → ⋮ → Split payment*, or *More Actions → Split payment*: one expense paid from two wallets,
e.g. a ₹1,000 dinner with ₹600 from Bank and ₹400 from Cash. Type the total and the first wallet's
part; the second gets the rest (with two currencies, type each part). It's saved as one transaction
per wallet, so both balances are right, linked so the all-wallets Daily Log shows a single line.
Expenses on an active trip's dates go on the trip.

## Group trips

On a trip, *Group* adds friends to it. While the trip is active, shared expenses from
*Friends → Add expense* (everyone on the trip is preselected) or Quick Add with `@all`
(`900 dinner @all`, also `@everyone`) are recorded for the whole group, including what friends owe
each other, which Friends alone doesn't track. The group page shows:

- each member's balance for the trip ("gets back ₹900", "owes ₹600"),
- **the payments that settle the trip**, with *Paid* to record each one. Yours match what Friends
  shows for each friend, so the two never disagree; between friends, they're simplified to as few
  payments as possible. Payments involving you are also recorded in Friends, like Settle up,
- the trip's shared expenses. One you weren't part of ("Aman paid for Riya", saved from Friends →
  Add expense) only changes the trip's balances; long-press it to remove it.

Amounts in other currencies are converted to your primary currency. Only splits where everyone is
on the trip go into it, so rent with a flatmate during the trip stays out.

*Summary* on a trip makes a shareable image: total spent against the budget, per day and per
category, and who still pays whom. *Share image* sends it to WhatsApp or anywhere else.

## Captured payments (Android)

*More Actions → Captured*: payments from Google Pay, PhonePe, Paytm, BHIM, CRED, bank apps and bank
SMS (HDFC, SBI, ICICI, Axis, Kotak and others) appear here to add with one tap, after you switch on
*Cashew - Wise payment capture* in Android's Notification access.

- Only notifications that look like a payment are kept (an amount plus debited, paid, received…),
  on the phone. OTPs, collect requests, failed payments, mandates and bill reminders are ignored.
- Amount, direction, payee (also from UPI IDs like `rahul.sharma@okaxis`), account digits and UPI
  reference are read from the text. A payment notified by both the UPI app and the bank shows once.
- *Add* uses the category learned from the payee's earlier transactions (or asks), and the active
  trip; *Edit* opens the full form; *Dismiss* drops it. A message at start up says when there are new
  ones. *Capture from all apps* adds banks that aren't on the built-in list.
- It works while the app is closed. The app doesn't send captured payments anywhere (Android's own
  phone backup may include app data, as for any app).
- Android 13+ greys out the switch for apps installed from an APK ("Restricted setting"): the page's
  *Open App info* button → ⋮ → *Allow restricted settings*, then switch it on.

### Rules

*Rule* on a captured payment (or *Captured → Rules*) makes a rule from a payee ("Swiggy") and/or
the last digits of an account or card ("1234"), for payments, money received or both:

- it sets the category, the wallet ("card …1234 → HDFC Credit Card", rupee wallets only, as
  captured amounts are rupees) and optionally the title, so *Add* doesn't ask;
- rules combine, the most specific first: "Swiggy Instamart → Groceries" wins over
  "Swiggy → Food", and "…1234 → HDFC" adds the wallet to either;
- **Add automatically** adds matching payments without asking, when you open the app (or the
  Captured page). They're listed under *Added automatically* with **Undo**, which deletes the
  transaction and puts the payment back to review (and it isn't added automatically again).

| A rule | Added automatically, with Undo |
|---|---|
| <img src="docs/screenshots/app/capture-rule.jpg" width="240"> | <img src="docs/screenshots/app/capture-rules.jpg" width="240"> |

## Home screen widgets (Android)

Long-press the home screen → *Widgets* → *Cashew - Wise*:

| Widget | Size | Shows | Tap |
|---|---|---|---|
| **Quick add** | 4×1 (2–5 wide) | Expense, Income, Type it, Captured | each opens its screen: a new expense or income, Quick Add ("250 taxi"), or the captured payments to review |
| **Today's spending** | 4×1, resize to 4×2+ | today's total and count (and income); taller: this week, this month and today's latest transactions | the total opens today's transactions; **+** a new expense |
| **Trip** | 4×2 | the active Trek & Travel trip: spent, left of the budget with a progress bar, day *N* of *M*, what's left per day | Trek & Travel |
| **Friends balance** | 3×1 | what you're owed, what you owe, who owes you most | Friends |

<img src="docs/screenshots/app/widgets.jpg" width="560">

- They use the app's widget colours (*Settings → Widgets*: theme and opacity), light or dark.
- Amounts are in the primary currency, worked out the same way as the app (paid expenses; not
  transfers, balance corrections or what friends owe). They're updated whenever transactions, trips
  or friends change and when the app opens or goes to the background.
- **Today resets at midnight on its own**, even if the app isn't opened (a non-waking alarm redraws it
  within 15 minutes after midnight); the trip's day count moves on too.
- The upstream widgets (Net total, Transaction and Transfer shortcuts) are still there, and now
  actually update: the fork's new app id had silently broken their refresh.

Flags: the widgets show amounts on your home screen to anyone who sees it. Payments captured or
auto-added while the app is closed appear on the widgets after the app is next opened.

## Attachments and automatic backups

Without Google Drive, *Add attachment* in a transaction's notes keeps the receipt photo (camera or
gallery, resized) or file on the phone, linked from the note. Tapping it shows the photo.

*Settings → Backups → Automatic backups* (Android, on by default, weekly) saves the data file to
`Download/Cashew-Wise` and keeps the newest 5 (daily and 3/5/10 can be chosen), and copies
attachments to `Download/Cashew-Wise/attachments`. These files stay when the app is uninstalled, so
moving to a new version is: install it, *Import Cashew - Wise Data File* and pick the newest backup,
then *Restore attachments*. No backup is made while the app is empty, so a fresh install never
writes an empty "newest" backup.

Backups also run **in the background** (Android's WorkManager checks twice a day, when the battery
isn't low), so they happen even if the app isn't opened for a week. The background job copies the
data file only while no write is under way, checks the copy with SQLite, and keeps the same number
of backups. Settings (trips, rules, UPI IDs) are saved into the data file whenever the app goes to
the background, so they're included.

**Password-protect backups** encrypts the backups and the receipt copies (AES-256-GCM, with the key
made from your password by PBKDF2-HMAC-SHA256 with 210,000 iterations): files end in `.cwbak`, and
*Import Cashew - Wise Data File* and *Restore attachments* ask for the password. Only the key is
kept on the phone, in the app's private storage, never the password and never in the data file or
backups. Turning it on offers to delete the unprotected copies made before.

Flags:

- **A forgotten password can't be recovered**, and neither can the backups made with it.
- After reinstalling, importing a protected backup asks for its password and keeps protecting new
  backups with it. Changing the password re-encrypts the receipt copies; older data-file backups
  still need the password they were made with.
- Android's own phone backup (Google backup, device transfer) can include the app's private data,
  the stored key as well as the data itself, as for any app.
- After a reinstall, Android only lets the app delete backups it made since, so delete older
  unprotected files in a file manager.
- *Export Cashew - Wise Data File* (manual) stays unencrypted.

<img src="docs/screenshots/app/backups-protected.jpg" width="240">

## How the paywall worked

See [`docs/PAYWALL_ANALYSIS.md`](docs/PAYWALL_ANALYSIS.md) for the full write-up. In short, every
Pro check in Cashew goes through a single function, `hidePremiumPopup()` in
`budget/lib/pages/premiumPage.dart`, which returns `true` when a purchase id is stored locally. CashEW
replaces that file with no-op shims that keep the same names, so upstream call sites still merge
cleanly.

## Getting the app

**Download the latest APK from [Releases](https://github.com/Maaariyo/CashEW/releases/latest).**
Pick `Cashew-Wise-…-arm64-v8a.apk` for almost any phone made after 2017, or `Cashew-Wise-…-universal.apk`
if unsure. `SHA256SUMS.txt` lists the checksums.

**iPhone and iPad (iOS 13+):** `Cashew-Wise-…-ios-unsigned.ipa` from the same release. It isn't
signed (no App Store, no Apple developer account), so sideload it with your Apple ID using
[AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io). With a free Apple ID it has to
be refreshed every 7 days. Captured payments and automatic backups are Android only: iOS doesn't
let apps read other apps' notifications and has no shared Download folder.

To publish a new release: *Actions → Build → Run workflow*, enter a tag such as `v5.4.3-ew.2` and
run it (or push a tag starting with `v`). The workflow builds the APKs, creates the tag and attaches
the APKs to a release with the notes from `.github/release-notes.md`. A macOS job builds the
unsigned iOS IPA and adds it to the same release. Every other push still builds both as workflow
artifacts (`cashew-wise-apk`, `cashew-wise-ios`).

> **Signing:** unless the `KEYSTORE_*` secrets below are set, each CI run is signed with a new
> throwaway key, so a newer APK will not install over an older one. Set up a signing key before
> you rely on updates.

## Building locally

Requirements: Flutter **3.19.6** (upstream pins `intl 0.18.1`, which newer Flutter versions reject),
JDK 17 and the Android SDK (platform 34).

```bash
cd budget
flutter pub get
flutter build apk --release
# or with your own Firebase project:
flutter build apk --release --dart-define-from-file=firebase.env.json
```

Without a `android/key.properties` the release build is signed with the debug key.

To test on an Android emulator or phone with an AI agent (mobile-mcp), see
[docs/ANDROID-TESTING.md](docs/ANDROID-TESTING.md).

## Cloud features

CashEW does not use the original developer's Firebase project or Google OAuth clients. Out of the box
the app is fully offline: local backups, CSV import and export all work.

| Feature | Needs |
|---|---|
| Google Drive backup and cross-device sync | A Google Cloud OAuth client for your package name and signing SHA-1 |
| Shared budgets, in-app feedback | Your own Firebase project with Firestore |

Setup steps are in [`docs/FIREBASE.md`](docs/FIREBASE.md).

Builds without your Firebase settings (`firebase.env.json` / the `FIREBASE_ENV_JSON` secret) hide
everything that needs a Google sign-in, since it can't work there: the onboarding and settings
sign-in buttons, Google Drive backups and the backup reminder, attachments (uploaded to Drive) and
Gmail transaction scanning, plus Feedback and shared budgets (Firestore). Releases from this
repository are such builds.

## CI secrets

| Secret | Purpose |
|---|---|
| `KEYSTORE_BASE64` | `base64 -w0 release.jks` of your upload/signing keystore |
| `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` | Keystore credentials |
| `FIREBASE_ENV_JSON` | Contents of your `firebase.env.json` (optional) |

Without the keystore secrets every release is signed with a throwaway key, so Android refuses to
install a new release over an old one. To fix that once, on any computer with Java:

```sh
keytool -genkeypair -v -keystore release.jks -storetype JKS -keyalg RSA -keysize 4096 \
  -validity 10000 -alias cashew-wise
base64 -w0 release.jks > release.jks.b64   # macOS: base64 -i release.jks -o release.jks.b64
```

Then in GitHub: *Settings → Secrets and variables → Actions → New repository secret*, add
`KEYSTORE_BASE64` (contents of `release.jks.b64`), `KEYSTORE_PASSWORD` and `KEY_PASSWORD` (the
passwords you chose) and `KEY_ALIAS` (`cashew-wise`). Keep `release.jks` and the passwords safe
offline: losing them means one more uninstall, leaking them lets someone else sign updates. The
first release after this still needs one export, uninstall, install and import; every later one
installs as an update.

## Keeping up with upstream

The upstream history is preserved, so new Cashew releases merge directly:

```bash
git remote add upstream https://github.com/jameskokoska/Cashew.git
git fetch upstream
git merge upstream/main
```

Conflicts in `budget/lib/pages/premiumPage.dart` should always be resolved by keeping the CashEW
version. If upstream adds a new Pro gate, add a matching no-op shim there.

## Licence and trademarks

GPL-3.0, same as upstream; see [`LICENSE`](LICENSE). The GPL covers the code, not the Cashew name or
logo. If you plan to publish CashEW on an app store, change the name and icon first.
