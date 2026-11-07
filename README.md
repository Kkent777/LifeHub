# LifeHub

A native iPhone organiser for tasks, bills, expiry dates and routines. LifeHub stores items in SwiftData, schedules local notifications and shows completion history with Swift Charts.

Recurring items retain their completion history when the next occurrence is created. Open-Meteo forecasts help plan outdoor activities. An optional Gemini planner turns a written goal into task drafts for review before saving.

## Run locally

Open `LifeHub.xcodeproj` in Xcode, select the **LifeHub** scheme and choose an iPhone simulator running iOS 17 or later. Build and run with **⌘R**. To run on a physical iPhone, select your development team under **Signing & Capabilities**.

The core organiser works without an account. To enable AI drafts, open **AI Planner → AI connection** and enter your Gemini API key. The app stores it in the device Keychain.

## Tests

Use **Product → Test** in Xcode. To run the unit tests from a terminal, substitute an installed simulator name:

```sh
xcodebuild -project LifeHub.xcodeproj -scheme LifeHub \
  -destination 'platform=iOS Simulator,name=YOUR_SIMULATOR' \
  -only-testing:LifeHubTests -parallel-testing-enabled NO test
```

Demo-data and live-notification checks are opt-in. An ordinary launch starts without demo records.

## Data and integrations

Items are stored on the device. Weather lookups send a city or coordinates to [Open-Meteo](https://open-meteo.com/). [Gemini](https://ai.google.dev/) receives the goal entered in the planner and the current date and time zone. Saved organiser items stay on the device. Notification delivery and background weather updates depend on device settings. Calendar integration, automatic location tracking and cloud account sync are outside the current feature set.

## Credits

Built with SwiftUI, SwiftData, Swift Charts, UserNotifications, Foundation and Security. Development, documentation and artwork used AI assistance with developer review. Third-party services and materials retain their respective terms.
