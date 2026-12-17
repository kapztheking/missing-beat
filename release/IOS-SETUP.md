# Missing Beat on your iPhone

The iOS project is already in this repo. Version **1.0.0**, build **12** (`pubspec.yaml` is `1.0.0+12`). The app plays offline: 1416 songs, a daily challenge, and a profile saved on the phone. Ranked matches and online rooms stay on “coming soon” until a build is made with a server address.

You do not need a Mac. After Apple accepts your Developer Program enrolment, do the steps below on a Windows PC or on the iPhone’s browser. Then GitHub Actions builds the app and sends it to TestFlight.

## 1. Create an App Store Connect API key

1. Open [App Store Connect](https://appstoreconnect.apple.com) → **Users and Access** → **Integrations** → **App Store Connect API**.
2. Generate a key with the **Admin** role. App Manager can upload builds, but Admin is what lets the workflow register the bundle id.
3. Download the `.p8` file. Apple shows it once. Keep it private.
4. Copy the **Key ID** and the **Issuer ID** shown on that page.

Team ID: App Store Connect → **Users and Access** → your name, or [developer.apple.com/account](https://developer.apple.com/account) → **Membership details**. It is 10 characters.

## 2. Put four secrets on the GitHub repo

Repo **kapztheking/missing-beat** → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**.

| Secret | Value |
|---|---|
| `ASC_KEY_ID` | Key ID |
| `ASC_ISSUER_ID` | Issuer ID |
| `ASC_KEY_P8` | The whole `.p8` file (the text, including `BEGIN PRIVATE KEY`), or that text encoded as base64 |
| `APPLE_TEAM_ID` | Team ID |

Do not commit the `.p8` file.

## 3. Create the app record if the first workflow run asks you to

The workflow runs `fastlane produce` with the API key and tries to register bundle id `uk.co.teexpress.missingbeat` and an App Store Connect app named **Missing Beat** (SKU `missingbeat001`). That works when the key is Admin and your fastlane build supports API-only setup.

If the log says it needs an Apple ID login, create the record yourself (no Mac):

1. [App Store Connect](https://appstoreconnect.apple.com) → **Apps** → **+** → **New App**.
2. Platform **iOS**, name **Missing Beat**, language English (UK), bundle id **uk.co.teexpress.missingbeat**, SKU **missingbeat001**.
3. If the bundle id is not in the list: [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list) → **+** → **App IDs** → App → bundle id `uk.co.teexpress.missingbeat`, name Missing Beat. Then return to step 2.

## 4. Run the build

GitHub → **Actions** → **iOS TestFlight** → **Run workflow**. It also runs when you push a tag such as `v1.0.0`.

The macOS runner signs with an Apple Distribution certificate and an App Store profile created through the API key (`get_certificates` and `get_provisioning_profile`), then uploads the IPA. The first run can take a while. Each later upload needs a higher build number: change `1.0.0+12` in `pubspec.yaml` to `1.0.0+13`, commit, and run the workflow again.

Apple allows only a few distribution certificates. If a later run says the certificate limit is reached, revoke an unused “Apple Distribution” certificate under Certificates, Identifiers & Profiles and run the workflow again. The private key from an old runner is not reusable.

## 5. Install on your iPhone

App Store Connect → **TestFlight**. Wait until the build finishes processing. Install **TestFlight** from the App Store, then install **Missing Beat**. Internal testing does not need screenshots.

## App Store (after TestFlight)

Before **Add for Review**:

**Privacy.** For this offline build, answer the nutrition labels as **Data Not Collected**. The phone stores a nickname and scores only on the device. Publish `release/PRIVACY-DRAFT.md` at a public URL and paste that URL into App Store Connect. Fill in the controller and contact line in the draft first. If you later turn on the game server, update the label to include name, user ID, and gameplay data.

**Age rating.** Suggested answers: violence none, horror none, gambling none, unrestricted web access no, contests no. Sexual content, profanity, and alcohol or drug references: **Infrequent / Mild**, because some song titles are suggestive or mention drinking. Apple will show the rating that follows from those answers, usually 12+.

**Screenshots.** On the iPhone, screenshot the menu, a question, and the result screen (three is enough). Upload those. App Store Connect shows the exact pixel size it wants for your phone; screenshots taken on the device are the right size. This project is iPhone only, so iPad screenshots are not required.

**Category.** Games. Subtitle idea: Guess the song. Beat the clock.
