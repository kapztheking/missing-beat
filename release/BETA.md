# Private beta handoff
Set repository variable GAME_API to the HTTPS server origin before running mobile builds. Do not distribute builds with an empty or emulator-only API origin. Use a private GitHub repository, run Build and test, download the Android debug artifact and install on a test device. The iOS simulator build is not installable on an iPhone; use a signed archive and TestFlight after developer enrolment. Deploy the server Dockerfile with a persistent /data volume and HTTPS. Restrict access to trusted testers until production security is reviewed.

Tester acceptance: solo correct/wrong/pass, hangman six lives, two-device private match, ranked matchmaking, daily challenge, restart persistence, account deletion, network interruption, background/resume. Record device, OS, build, expected and actual result. Do not enable ads or purchases during beta.

Local browser smoke tests are included; they do not establish native or internet multiplayer readiness.
