# What each screen is for

One section for each screen: how a person gets there, who uses each thing on it, what they came to do, and how often, the most
used first. Came to is what a newcomer would say they want, and never names the control. The Owner column holds only the
owner's own typed words. A screen with no section has not been reviewed.

## Tidbits Club

Files: TidbitsTrivia/iOS/Views/ClubPaywallView.swift, TidbitsTrivia/macOS/ClubPaywallView_macOS.swift, TidbitsTrivia/tvOS/ClubPaywallView_tvOS.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/ClubPaywall.kt
Views: ClubPaywallView, ClubPaywallView_macOS, ClubPaywallView_tvOS, ClubPaywallScreen, ClubHubScreen
From: Play > Tidbits Club
For: see what Club adds, and join it

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| What Club adds | someone who plays often | learn what they would get for the money | most visits | |
| Join, with its price | someone convinced | pay and start | rarely | |
| Try Again, when nothing to buy came up | someone ready to pay | have another go at seeing what it costs | rarely | |
| Restore Purchases | someone with a new phone | get back what they already paid for | rarely | |

## Create a quiz

Files: TidbitsTrivia/iOS/Views/CreateQuizView.swift, TidbitsTrivia/tvOS/CreateView_tvOS.swift
Views: CreateQuizView, CreateView_tvOS, TVQuizDetail
From: Create
For: play a quiz on any subject they like

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The subject, with Generate Quiz | someone with something on their mind | be asked about it | most visits | |
| Ideas to start from | someone with no subject yet | find one worth trying | many visits | |
| How to play it | someone with a favorite kind of question | play it their way | some visits | |

## Records

Files: TidbitsTrivia/iOS/Views/RecordsView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/Profile.kt
Views: RecordsView, ProfileScreen, KnowledgeAtlasScreen, DomainDrillDialog, StoryArchiveScreen, StoryDetailSheet
From: Records
For: see how they are doing

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Streak, accuracy, and games | someone who plays most days | know whether they are getting better | most visits | |
| Your games | someone who just lost one | see what they got wrong | many visits | |
| Subjects | someone curious | find out what they know best | some visits | |

## One past game

Files: TidbitsTrivia/iOS/Views/RecordsView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/AppRoot.kt
Views: GameRecapSheet, RecapDialog, AllGamesDialog, BestAttemptsDialog
From: Records > an item
For: look over the questions of a game they played

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The questions, with their answers | someone who missed a few | learn the right ones | most visits | |
| The score | the same | remember how it went | many visits | |

## Duels

Files: TidbitsTrivia/iOS/Views/ProfileView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/LeaderboardScreen.kt
Views: DuelsView, DuelsScreen
From: Records > Duels
For: play a friend on the same questions, each in their own time

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Challenges, with Play | someone a friend challenged | answer it | most visits | |
| Finished duels, with who won | someone who played yesterday | find out who won | most visits | |
| Rematch | someone who lost | try that friend again | some visits | |

## Leaderboard

Files: TidbitsTrivia/iOS/Views/ProfileView.swift, TidbitsTrivia/macOS/LeaderboardView_macOS.swift, TidbitsTrivia/tvOS/SettingsView_tvOS.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/LeaderboardScreen.kt, windows/Tidbits.App/Views/LeaderboardView.axaml, windows/Tidbits.App/Views/LeaderboardView.axaml.cs
Views: LeaderboardView, LeaderboardView_macOS, LeaderboardView_tvOS, LeaderboardScreen
From: Records > Leaderboard
For: see where they stand

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The names and points | someone after a good week | see how far up they are | most visits | |
| Duel, beside a friend | someone just behind a friend | take them on | some visits | |

## Marathon result

Files: TidbitsTrivia/iOS/Views/MarathonResultsView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/AppRoot.kt, TidbitsTrivia/tvOS/GameView_tvOS.swift
Views: MarathonResultsView, GameScreen, TVMarathonResultsView
From: Play > Marathon
For: see how two hundred questions went

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Score, accuracy, and the change since last time | someone who just finished | know whether they beat their last one | most visits | |
| Where they stood by subject | the same | see what to work on | many visits | |
| Start a new Marathon | someone who wants another try | begin again straight away | rarely | |
| Done | everyone, once they have read it | get back to Play | most visits | |
| See Marathon history | someone who plays them often | compare with earlier long games | rarely | |

## Marathon history

Files: TidbitsTrivia/iOS/Views/HomeView.swift, TidbitsTrivia/iOS/Views/MarathonResultsView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/AppRoot.kt, TidbitsTrivia/tvOS/MarathonHistoryView_tvOS.swift
Views: MarathonHistoryView, MarathonHistoryScreen, TVMarathonHistoryView
From: Tidbits Club > Marathon > History
For: look back at the long games they finished

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The finished runs, with their scores | someone who plays them often | see whether they are improving | most visits | |

## Multiplayer

Files: TidbitsTrivia/iOS/Views/VersusContainerView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/Versus.kt
Views: MultiplayerSheet, MatchingPanel
From: Play > Multiplayer
For: play against somebody now

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Quick Match | someone alone with five minutes | play a real person | most visits | |
| Play the House CPU | someone who cannot wait | start at once | many visits | |
| A room, with its code | two friends apart | play each other | many visits | |

## Trivia Night

Files: TidbitsTrivia/iOS/Views/HomeView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/NightLive.kt, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/LiveRoom.kt, TidbitsTrivia/iOS/Views/NightContainerView.swift, TidbitsTrivia/tvOS/NightView_tvOS.swift, TidbitsTrivia/Core/Models/GameMode.swift, TidbitsTrivia/tvOS/GameView_tvOS.swift
Views: NightEntrySheet, HostLobby, NightPlaying, LiveRoomScreen, TVNightContainer, NightSetupView_tvOS, TVRoundIntroView
From: Play > Trivia Night
For: play a night of rounds with the people in the room

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Start a night | whoever has everyone over | get a game going | most visits | |
| Join a game | someone who was given a code | get in with the others | most visits | |

## Link Wall

Files: android/app/src/main/java/com/learningischange/tidbitstrivia/ui/LinkWall.kt
Views: LinkWallScreen
From: Play > Link Wall
For: sort sixteen facts into four groups

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The tiles, with Submit | someone who likes a puzzle a day | work out what belongs together | most visits | |

## Expeditions

Files: android/app/src/main/java/com/learningischange/tidbitstrivia/ui/AppRoot.kt
Views: ExpeditionsHubScreen, ExpeditionMapScreen, ExpeditionStageResultScreen
From: Tidbits Club > Expeditions
For: work through one subject a stage at a time

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The expeditions, and the stages of one | someone who wants to learn a subject | take the next step | most visits | |

## Customize a game

Files: android/app/src/main/java/com/learningischange/tidbitstrivia/ui/AppRoot.kt
Views: CustomizeSheet
From: Play > Customize
For: set up a game their own way

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Mode and category, with Start | someone who wants history today | play only that | most visits | |
| Save preset | someone who does it every day | not choose it again | rarely | |

## Previous Tidbits

Files: android/app/src/main/java/com/learningischange/tidbitstrivia/ui/AppRoot.kt, css/styles.css, js/app.js
Views: DailyArchiveSheet, dialog bindHome in app.js
From: Play > Previous Tidbits
For: play a day they missed

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The days, each with Play | someone who was away | catch up | most visits | |

## A shared question

Files: android/app/src/main/java/com/learningischange/tidbitstrivia/ui/SharedItemScreen.kt
Views: SharedItemScreen
From: open
For: see the question a friend sent

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The question and its answer | someone who followed a link | find out the answer | most visits | |
| Play Tidbits | the same, now curious | try some more | many visits | |
| Read on Wikipedia | someone who wants the story | learn more about it | some visits | |

## Today's board

Files: TidbitsTrivia/Core/Views/DailyBoardContent.swift, js/app.js
Views: DailyBoardView, DailyBoardContent
From: Play > Today's Tidbit > See today's board
For: see how they did against everyone else today

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The day, and where they placed | someone who just finished today's set | compare themselves | most visits | |
| The other players' scores | the same | see who is ahead | many visits | |

## A game in play

Files: TidbitsTrivia/iOS/Views/GameContainerView.swift, TidbitsTrivia/iOS/Views/NightContainerView.swift
Views: GameContainerView, TVGameContainer
From: Play > a mode
For: answer the question in front of them

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The question and its answers | anyone playing | pick the right one | most visits | |
| The score and the place in the set | the same | know how it is going | many visits | |

## Settings

Files: android/app/src/main/java/com/learningischange/tidbitstrivia/ui/Settings.kt, TidbitsTrivia/tvOS/SettingsView_tvOS.swift
Views: SettingsScreen, SettingsView_tvOS
From: Records > Settings
For: change how the app sounds and looks

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Sound, haptics, and appearance | someone in a quiet room | turn something off | rarely | |

## Play on a television

Files: android/app/src/main/java/com/learningischange/tidbitstrivia/ui/TvFocus.kt
Views: AppRoot
From: open
For: see where the remote is, and start a game

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The focused card or button | someone on a couch with a remote | know what OK will press | most visits | |

## App window

Files: windows/Tidbits.App/Views/MainWindow.axaml
Views: MainWindow
From: open
For: get to the part of Tidbits they came for

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The places down the side | anyone opening the app | start a game, or look something up | most visits | |
| The menu bar | someone running a live night | do something to the show | some visits | |
