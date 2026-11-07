# LifeHub

A native iPhone organiser for tasks, bills, expiry dates and routines, built with **SwiftUI and SwiftData**.

LifeHub connects everyday responsibilities with local reminders, activity weather, completion insights and an optional AI planner. It began as a university project and is presented here as a personal portfolio application by **Chenglin Li**.

## What the app does

- **Today and Life:** create, edit, search, filter, complete and delete four kinds of item. Changes use explicit save and rollback rather than saving unfinished forms.
- **Recurring responsibilities:** retain completed history and calculate the next occurrence, including month ends and daylight-saving boundaries.
- **Weather planning:** look up a city and compare a task or routine's activity time with an Open-Meteo forecast. Cached results retain their timestamp when the network is unavailable.
- **Notifications:** manage permission, deadline reminders and weather-dependent reminder reconciliation.
- **Insights:** explore completion history by date and category, with charts that lead back to the underlying records.
- **AI Planner:** turn a written goal into editable task drafts through Google Gemini. Review and explicitly confirm the drafts before saving them.

## Run locally

1. Clone the repository and open `LifeHub.xcodeproj` in Xcode.
2. Select the shared **LifeHub** scheme and an installed iPhone simulator.
3. Run with **⌘R**. No third-party Swift packages are required.
4. For a physical device, choose your own development team under **Signing & Capabilities**.

The deployment target is iOS 17. The public source was compiled with Xcode 27.1; this does not establish testing on every supported iOS version.

The core organiser works without an account or an AI key. For the optional planner, open **AI Planner → AI connection** and enter your own Gemini key. It is stored in the device Keychain. No shared credential is included in this repository. Live AI availability depends on your provider access and configured model.

## Structure

| Directory | Responsibility |
| --- | --- |
| `LifeHub/App` | Startup and app navigation |
| `LifeHub/Models` | Persistent entities and editable draft values |
| `LifeHub/Features` | Screens, forms and feature-specific presentation |
| `LifeHub/Services` | Persistence transactions, recurrence, weather, reminders and AI integration |
| `LifeHub/Shared` | Shared visual styling and preview support |
| `LifeHubTests` | Unit and integration tests, including a synthetic migration fixture |
| `LifeHubUITests` | Interface and workflow tests |

## Tests

Use **Product → Test** in Xcode. To run the regular unit suite from a terminal, substitute a simulator installed on your machine:

```sh
xcodebuild -project LifeHub.xcodeproj -scheme LifeHub \
  -destination 'platform=iOS Simulator,name=YOUR_SIMULATOR' \
  -only-testing:LifeHubTests -parallel-testing-enabled NO test
```

Publication verification: Xcode 27.1 built the app and test targets, and **85/85 regular unit tests passed** on an isolated iOS 27.0 iPhone 18 Pro simulator. UI tests were compiled but not executed in this review.

Some demonstration-data and live-notification checks are explicitly opt-in. Ordinary app launch does not insert demonstration records. Build products, result bundles, signing profiles, personal Xcode state and course submission documents are excluded from this public repository.

## Data and limitations

Items remain in the local SwiftData store. Weather requests send a city query or coordinates to Open-Meteo. AI generation sends the entered goal and current date/time zone; it does not upload the saved Life item collection. Background weather refresh and physical-device notification delivery are not guaranteed by a successful simulator build.

This is a portfolio prototype, not a claim of production deployment or support. Calendar integration, automatic location tracking and cloud account synchronisation are not implemented features.

## Credits

Built with Apple SwiftUI, SwiftData, Swift Charts, UserNotifications, Foundation and Security. Weather is provided by [Open-Meteo](https://open-meteo.com/); optional AI generation uses [Google Gemini](https://ai.google.dev/). Implementation, debugging, documentation and artwork used AI assistance, with developer review. Third-party services and materials retain their respective terms.

中文：LifeHub 是个人生活与学习事项管理作品，涵盖本地数据、周期事项、天气提醒、历史统计及需用户确认的 AI 计划草稿。此仓库保留可阅读和构建的项目代码，课程提交、评分与个人配置单独保存。

[中文项目简介（PDF）](docs/portfolio/Project-Brief-ZH.pdf)
