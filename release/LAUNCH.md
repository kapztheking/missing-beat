# Missing Beat 1.0 — release preparation (not approved for production)

## Build and deploy
1. Create a private source repository and upload this directory. Run the included GitHub Actions workflow. Android debug APK and iOS simulator builds are not store releases. Fix all compiler/test failures before proceeding.
2. Provision a single-instance Node 22 container with persistent /data storage and HTTPS reverse proxy. Build from server/ using its Dockerfile. Configure PORT=8080 and PROFILE_FILE=/data/profiles.json. Back up /data, test restoration, configure request throttling and monitoring. Do not scale horizontally with the current JSON storage.
3. Set GAME_API to the actual HTTPS origin with --dart-define=GAME_API=https://YOUR-HOST. Configure Android INTERNET permission and verify iOS keychain settings. Test on two physical devices, including background/resume, poor connectivity and account deletion.
4. Register Apple and Google developer accounts in the owner's name or chosen company. Confirm unique bundle IDs, signing credentials, tax/bank details, age rating and store agreements. Build signed AAB and iOS archive, upload to internal testing and TestFlight. Complete applicable testing requirements before public submission.

## Release blockers
- No native build has been run here; Flutter and Xcode unavailable. No cloud host or developer credentials provided.
- Active rooms and matchmaking are memory-only; implement durable match state and expiry, rate limits, recovery and abuse reporting before public ranked play. JSON storage is single-instance only.
- Catalogue is manually drafted and structurally tested, not independently verified. Review every title, artist, spelling and category. No lyrics, recordings or artwork included.
- Brand and name require clearance. Privacy draft needs controller/contact, retention periods, processor details, international transfers and final data disclosures.
- Ads and purchases are not integrated. Launch beta without them. For paid release configure store products and receipt validation, restore purchases, consent and privacy disclosures. Do not sell XP or time advantages. Test sandbox purchases and refunds. Proposed products: remove_ads (nonconsumable), vip_monthly and vip_annual (subscriptions). Prices provisional.
- Account deletion is implemented but backup retention, opponent match history impact, queue cleanup and account recovery need further review. Usernames require moderation/reporting before public launch.

## Store listing draft
Name: Missing Beat (provisional)
Subtitle: Guess the song. Beat the clock.
Description: Complete missing words from familiar song titles, test your music knowledge in solo and Hangman challenges, and challenge friends to timed battles. Climb the rankings and try a fresh daily challenge. No music playback or singing recognition in this version.
Screenshots must be captured from the actual tested app. Do not advertise features not enabled in the submitted build.
