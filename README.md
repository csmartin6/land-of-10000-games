# Land of 10,000 Games

An iPhone, iPad and Apple TV app that shows the next games for Minnesota pro teams and the Illinois Fighting Illini. Selecting a game opens the app it's streaming on (ESPN, FOX One, Peacock, Paramount+, HBO Max, Prime Video, DAZN, and more). Home screen name: **10K Games**.

## Features
- **Next Up** tab: each team's next game
- **Calendar** tab: every upcoming game, grouped by day
- Network → app mapping lives in `LandOf10000Games/Models/StreamingApp.swift`

## Teams
- Vikings (NFL), Twins (MLB), Timberwolves (NBA), Wild (NHL), Lynx (WNBA), Minnesota United (MLS)
- Illinois Fighting Illini (football, men's and women's basketball)

Edit the list in `LandOf10000Games/Models/Team.swift`.

## Stack
- Swift 6 + SwiftUI, one app target for iOS, iPadOS and tvOS (iOS/tvOS 18+)
- Schedule data from ESPN's public site API (unofficial, no key)

## Running
1. Open `LandOf10000Games.xcodeproj` in Xcode 27+.
2. Select the LandOf10000Games target → Signing & Capabilities → choose your Team (your Apple ID).
3. Pick an iPhone, iPad, or Apple TV (simulator or device) in the toolbar and press ⌘R.

## World map
The **World** tab maps games everywhere, filtered by day (live now, today, tomorrow, this week), sport, and the streaming apps you have.
- Games come from ESPN's scoreboards, one league and day at a time (`Services/WorldService.swift`). ESPN refuses clients that ask too fast, so it loads a few at once.
- City positions are in `Resources/places.tsv` (from Wikidata, CC0). Anything missing is looked up with Apple's geocoder and remembered.
- ESPN lists no US channel for rugby and cricket, so "Usually on RugbyPass TV / Willow" comes from who holds the rights (`WorldGame.usualApp`). Update it when rights change.
