using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Avalonia.Threading;
using CommunityToolkit.Mvvm.ComponentModel;
using Tidbits.Core.Models;
using Tidbits.Core.Networking;

namespace Tidbits.App.ViewModels;

/// One climbing-leaderboard row for the big screen (rank + leader accent). Colours are
/// decided by the VIEW from the projector's theme (`IsLeader`, `MoveKind` drive style
/// classes), never baked into the row as a brush: a brush chosen here could not follow
/// the Big Screen theme.
public sealed record LiveStandingRow(int Rank, string Name, int Score, bool IsLeader,
                                     string Move = "", string MoveKind = "")
{
    public bool HasMove => Move.Length > 0;
    public bool MoveUp => MoveKind == "up";
    public bool MoveNew => MoveKind == "new";
}

/// Wraps a LiveNightHost for the cockpit UI. LiveNightHost relays its LiveHostNet
/// changes (which fire on background SSE threads); this marshals them to the UI
/// thread so bindings update safely.
public sealed class LiveHostViewModel : ObservableObject
{
    public LiveNightHost Host { get; }

    public LiveHostViewModel(LiveNightHost host)
    {
        Host = host;
        Host.PropertyChanged += (_, _) => Dispatcher.UIThread.Post(() => OnPropertyChanged(string.Empty));
        // The default brand colour is resolved in the Big Screen theme; re-read on a switch.
        Services.Appearance.ProjectorThemeChanged += () => OnPropertyChanged(nameof(BrandBrush));
        // G6: a remote command arrives off the network thread; marshal it before
        // it touches the show.
        Host.PropertyChanged += (_, _) => Dispatcher.UIThread.Post(SyncScoreboardHold);
        Host.Net.RemoteCommandReceived += verb =>
            Dispatcher.UIThread.Post(async () => await RunRemoteVerb(verb));
        // A8.7: an element switched in the cockpit re-lays the projector.
        Elements.Changed += () => Dispatcher.UIThread.Post(() => OnPropertyChanged(string.Empty));
    }

    // ---- The projector's elements (macOS-DESIGN A8.7 / A8.9, WINDOWS-DESIGN 6.3c) ----
    // Every element of the live slide except the question and its answer is a
    // switch; a hidden element takes NO space, so the rest re-centres.
    public Tidbits.Core.Store.ProjectorElements Elements => Tidbits.Core.Store.ProjectorElements.Shared;
    public string EventTitleUpper => Host.Title.ToUpperInvariant();
    public bool ShowTitle => Elements.Shows("title");
    public bool ShowRoundLine => Elements.Shows("roundLine");
    public string RoundLine => $"ROUND {Host.RoundNumber}/{Host.RoundCount} · {Host.RoundTitle}";
    public bool ShowHeader => ShowTitle || ShowRoundLine;
    public bool ShowCountdown => Elements.Shows("countdown") && Host.SecondsRemaining is not null && !Host.Revealed;
    public bool ShowChrome => Elements.Shows("chrome");
    public bool ShowChromeRow => ShowChrome || ShowCountdown;
    public bool ShowPicture => Elements.Shows("picture") && !string.IsNullOrWhiteSpace(Host.Current?.ImageUrl);
    public string? PictureUrl => ShowPicture ? Host.Current!.ImageUrl : null;
    public double PictureHeight => Host.Revealed ? 190 : 300;
    public bool HasVotes => Host.Net.AnswersSnapshot().Count > 0;
    public bool ShowTally => (Elements.Shows("tally") || Host.CurrentIsPoll) && Host.Current is { } tq && tq.Options.Count > 0 && LiveScoring.IsMcq(tq) && (HasVotes || Host.Revealed);   // A2.10: a poll IS its tally; a Name-It has no ballot
    /// Votes per option, from the room's submissions.
    public IReadOnlyList<int> OptionTallies
    {
        get
        {
            var opts = Host.Current?.Options;
            if (opts is null) return System.Array.Empty<int>();
            var answers = Host.Net.AnswersSnapshot().Values;
            return opts.Select((_, i) => answers.Count(a => a.Choice == i)).ToList();
        }
    }
    /// The one line under the question before the reveal — the buzz cue on a buzz
    /// round (always), otherwise "Answer on your phones" (a switch).
    public bool ShowStatusLine => !Host.Revealed && !HasBuzz && (Host.IsBuzzRound || Elements.Shows("status"));
    public string StatusLine => Host.IsBuzzRound ? "BUZZ IN" : "Answer on your phones";

    /// A8.11: how many tables are in, on the BIG SCREEN. The cockpit has always known;
    /// the room did not, so only the host could tell whether the stragglers were still
    /// typing. Teams, not devices (G7), and hidden before anyone joins — "0 of 0
    /// answered" on a projector is noise.
    public bool ShowAnswersIn => !Host.Revealed && Elements.Shows("answersIn") && AnswersInLine.Length > 0;
    public string AnswersInLine => LiveProgress.AnswersIn(Host.AnsweredCount, Host.Net.JoinedTeams().Count) ?? "";
    public bool ShowStory => Elements.Shows("story") && HasRevealStory;
    /// A2.14: who played their joker on this round — said once, on its first question.
    public bool ShowJokers => Elements.Shows("jokers") && Host.JokersLine is not null;
    public string JokersLine => Host.JokersLine ?? "";
    public void CycleJoker(string uid)
    {
        var ahead = Host.JokerRoundsAhead.Select(r => r.Index).ToList();
        var cur = Host.PaperJoker(uid);
        int? next = null;
        if (cur is null) next = ahead.Count > 0 ? ahead[0] : null;
        else { var i = ahead.IndexOf(cur.Value); next = i >= 0 && i + 1 < ahead.Count ? ahead[i + 1] : null; }
        Host.SetPaperJoker(uid, next);
    }
    public bool ShowSource => Elements.Shows("story") && HasRevealSource;
    /// The answer capsule is for a NON-MCQ reveal; an MCQ's tally already lights the
    /// correct option, and saying it twice is the kind of clutter A8.7 exists to cut.
    public bool ShowRevealAnswer => Host.Revealed && !(Host.Current is { } rq && rq.Options.Count > 0 && LiveScoring.IsMcq(rq));
    public bool ShowTeams => Elements.Shows("teams");
    public IReadOnlyList<LiveStandingRow> TeamChips => RankedStandings.Take(5).ToList();
    public bool ShowJoinPanel => Elements.Shows("joinPanel") && Host.Net.IsOpen;
    public bool ShowBottomRow => ShowTeams || ShowJoinPanel;
    public bool ShowSponsor => Elements.Shows("sponsor") && HasSponsor;
    /// A8.9 resizing: a slide with little on it gives the question the room.
    public bool IsSparse => !ShowBottomRow && !ShowPicture && !ShowTally && !ShowStory;
    public double PromptSize => ShowPicture ? 40 : (IsSparse ? 68 : 50);
    public string ScreenMenuLabel => Elements.HiddenCount == 0 ? "Screen" : $"Screen · {Elements.HiddenCount} off";

    public bool IsLobby => Host.CurrentStage == LiveNightHost.Stage.Lobby;
    public bool IsPlaying => Host.CurrentStage == LiveNightHost.Stage.Playing;
    public bool IsEnded => Host.CurrentStage == LiveNightHost.Stage.Ended;
    /// Closing ends the night for everyone, so ask once a team has joined or a question is up.
    public bool ClosingNeedsConfirm => !IsEnded
        && (Host.CurrentStage == LiveNightHost.Stage.Playing || Host.Net.JoinedTeams().Count > 0);
    public bool IsReveal => Host.Revealed;
    public bool IsWagerRound => Host.IsWagerRound;
    /// A3.9: why the standings are up at the top of a wager round.
    public string WagerLine => HoldStandings
        ? "Wager round — the standings are on the big screen so the tables can stake; hide them when they are ready"
        : "Wager round — teams stake points (correct +stake, wrong −stake)";
    /// A9.2: the music bed is a quarter as loud while a clip plays.
    public bool BedDucked => Services.GameData.Shared.Value.Av.BedDucked;
    public void RefreshBed() { OnPropertyChanged(nameof(BedDucked)); }

    // Big-screen standings hold (3.39) — the host parks the current climbing
    // leaderboard on the projector between rounds; the question view yields to it.
    /// A2.15: Core opens the between-rounds scoreboard (from ANY path — the cockpit
    /// button, the keyboard, or the phone remote); the view only has to hold it up.
    private int _shownScoreboardEpoch;
    private void SyncScoreboardHold()
    {
        if (Host.ScoreboardEpoch == _shownScoreboardEpoch) return;
        _shownScoreboardEpoch = Host.ScoreboardEpoch;
        if (Host.CurrentStage == LiveNightHost.Stage.Playing) HoldStandings = true;
    }

    private bool _holdStandings;
    public bool HoldStandings
    {
        get => _holdStandings;
        private set { _holdStandings = value; OnPropertyChanged(nameof(HoldStandings)); OnPropertyChanged(nameof(ShowBigScreenStandings)); OnPropertyChanged(nameof(ShowQuestionScreen)); OnPropertyChanged(nameof(ShowBreakScreen)); }
    }
    public bool ShowBigScreenStandings => IsPlaying && HoldStandings;

    /// "SCORES AFTER ROUND 2", not a bare "STANDINGS". A host reading the scores
    /// out says which round they are for, and the Mac projector names it — this is
    /// the same slide on both desktops (COMPETITOR-SCAN G2).
    public string StandingsHeadline
    {
        get
        {
            // The round the standings are AFTER: the current one once any of its questions
            // has been revealed, else the previous one — a wager round opens on the
            // standings before its first question (A3.9).
            var n = Host.Revealed || Host.QuestionInRound.N > 1 ? Host.RoundNumber : Host.RoundNumber - 1;
            return n <= 0 ? "STANDINGS" : $"SCORES AFTER ROUND {n}";
        }
    }

    /// The between-rounds slide with no teams was a TITLE OVER AN EMPTY SCREEN —
    /// the same blank wall the macOS final standings had. A host who holds the
    /// scores before anyone has joined, or who runs on paper without adding the
    /// teams, shows the room nothing and cannot tell whether it is broken.
    public bool HasNoStandings => RankedStandings.Count == 0;
    // ---- G5 pick-a-category board -------------------------------------------
    // The board is a PHASE of a live round, not an interruption, so it takes
    // precedence over the question screen but not over a standings hold.
    // A3.14: a break takes the big screen over everything — the room is at the bar and
    // a question left up is a question someone answers late.
    public bool ShowBreakScreen => IsPlaying && Host.OnBreak;
    public bool ShowBoardScreen => IsPlaying && !Host.OnBreak && !HoldStandings && Host.ShowBoard && Host.CurrentBoard is not null;
    public bool ShowQuestionScreen => IsPlaying && !Host.OnBreak && !HoldStandings && !ShowBoardScreen;
    public bool IsOnBreak => Host.OnBreak;
    public string BreakHeadline => LiveBreak.Headline(Host.BreakUntil);
    public string BreakSubline
    {
        get
        {
            var clock = LiveBreak.ClockLine(Host.BreakUntil);
            return clock.Length == 0 ? "Grab a drink — the next round is coming up." : $"Grab a drink — {clock}.";
        }
    }
    public string BreakLabel => Host.OnBreak ? "Resume the game" : "Hold — the room is on a break";
    public Task ToggleBreak() => Host.SetBreak(!Host.OnBreak);
    public Task BreakFor(int minutes) => Host.SetBreak(true, minutes);
    public bool IsBoardRound => Host.IsBoardRound;
    public string BoardHeadline =>
        string.IsNullOrWhiteSpace(Host.BoardChooser) ? "PICK A CATEGORY"
                                                     : $"{Host.BoardChooser!.ToUpperInvariant()} PICKS";
    public string BoardSummary
    {
        get
        {
            var b = Host.CurrentBoard;
            // Thousands-separated, like the Mac slide. The room reads this off a
            // wall: "7500" and "7,500" are not equally legible at ten feet.
            return b is null ? "" : $"{b.Remaining.Count} left · {b.PointsRemaining:N0} points on the board";
        }
    }
    /// Column headers for the grid.
    public IReadOnlyList<string> BoardCategories =>
        Host.CurrentBoard?.Categories.Select(c => TriviaCategory.Named(c).Name.ToUpperInvariant()).ToList()
        ?? new List<string>();
    /// The grid in ROW-MAJOR order (tier by tier), so a uniform-grid panel with
    /// one column per category lays it out the way the room reads it. A HOLE is a
    /// cell with no question — it renders as an empty slot, never a pickable tile.
    public IReadOnlyList<BoardTile> BoardTiles
    {
        get
        {
            var b = Host.CurrentBoard;
            var outp = new List<BoardTile>();
            if (b is null) return outp;
            foreach (var t in b.Tiers)
                foreach (var c in b.Categories)
                {
                    var cell = b.Cell(c, t);
                    outp.Add(new BoardTile(c, t, cell is null ? "" : cell.Points.ToString(),
                                           cell is not null && !cell.Taken));
                }
            return outp;
        }
    }

    /// The grid's column count. Bound explicitly: a bare UniformGrid auto-squares
    /// its children, which is accidentally right for a 5x5 board and wrong for any
    /// other column count.
    public int BoardColumns => System.Math.Max(Host.CurrentBoard?.Categories.Count ?? 1, 1);

    /// One tile of the projector/cockpit grid. `Playable` is false for a taken
    /// cell AND for a hole, which is what keeps a dead tile unclickable.
    public sealed record BoardTile(string CategoryId, int Tier, string Label, bool Playable);

    // ---- G1 buzz round -------------------------------------------------------
    // Mirrors the Mac cockpit panel: name who buzzed, Correct awards and reveals,
    // Wrong rules them out and reopens the buzzer to the rest of the room.

    private readonly System.Collections.Generic.HashSet<string> _buzzedOut = new();

    /// The uid holding the buzzer, or null if nobody has buzzed (or everyone who
    /// has was already ruled out).
    public string? BuzzUid => Host.IsBuzzRound && !Host.Revealed
        ? LiveNightHost.FirstBuzz(Host.Net.AnswersSnapshot(), _buzzedOut)
        : null;

    public bool HasBuzz => BuzzUid is not null;

    /// "<team> buzzed!" for the BIG SCREEN. The room needs to see who got there
    /// first — that is the drama of the format, and without it only the host's
    /// laptop knows. Mirrors the Mac projector banner.
    public string BuzzBanner => HasBuzz ? $"{BuzzLabel.Replace(" buzzed", "")} buzzed!" : "";

    /// "<team> buzzed" — the host needs the NAME, not a uid, to call on a table.
    public string BuzzLabel
    {
        get
        {
            var uid = BuzzUid;
            if (uid is null) return "";
            var name = Host.Net.JoinedList().FirstOrDefault(j => j.Id == uid).Name;
            return $"{(string.IsNullOrWhiteSpace(name) ? "Team" : name)} buzzed";
        }
    }

    public async Task BuzzCorrect()
    {
        if (BuzzUid is not { } uid) return;
        await Host.Net.SetScore(uid, Host.Net.ScoreOf(uid) + Host.PointsPerCorrect);
        await Host.Reveal();
        NotifyBuzz();
    }

    /// A wrong buzz REOPENS the question to the rest — it does not end it.
    public void BuzzWrong()
    {
        if (BuzzUid is { } uid) _buzzedOut.Add(uid);
        NotifyBuzz();
    }

    /// Every new question reopens the buzzer to everyone.
    public void ClearBuzzedOut() { _buzzedOut.Clear(); NotifyBuzz(); }

    private void NotifyBuzz()
    {
        OnPropertyChanged(nameof(BuzzUid));
        OnPropertyChanged(nameof(HasBuzz));
        OnPropertyChanged(nameof(BuzzLabel));
        OnPropertyChanged(nameof(BuzzBanner));
    }

    public void ToggleHold() => HoldStandings = !HoldStandings;

    /// G3 negative marking, cycled 0 -> 1 -> 2 -> 0 from one control, because the
    /// cockpit is driven mid-show and a stepper is two targets to hit.
    public string PenaltyLabel => Host.WrongAnswerPenalty == 0
        ? "No penalty" : $"-{Host.WrongAnswerPenalty}/wrong";
    public void CyclePenalty()
    {
        Host.WrongAnswerPenalty = (Host.WrongAnswerPenalty + 1) % 3;
        OnPropertyChanged(nameof(PenaltyLabel));
    }

    /// Moderated standings with a 1-based rank + a gold accent for the leader — the
    /// climbing-leaderboard rows for the big screen.
    public System.Collections.Generic.IReadOnlyList<LiveStandingRow> RankedStandings =>
        Host.ModeratedStandings.Select((j, i) =>
        {
            // A2.15: how far this table moved since the last scoreboard, on the
            // between-rounds slide only — the final standings are not a comparison.
            var mv = HoldStandings && Host.ScoreboardMoves is { } m && m.TryGetValue(j.Name, out var got) ? got : (LiveStandingsMove.Move?)null;
            var chip = LiveStandingsMove.Label(mv) ?? "";
            var kind = mv?.Kind switch
            {
                LiveStandingsMove.Kind.Up => "up",
                LiveStandingsMove.Kind.New => "new",
                _ => "",
            };
            return new LiveStandingRow(i + 1, j.Name, j.Score, i == 0, chip, kind);
        }).ToList();

    /// A2.15: the one line the host reads out. Empty when nobody climbed, and on the
    /// night's first scoreboard.
    public string BiggestClimbLine =>
        HoldStandings && Host.ScoreboardMoves is { } m ? LiveStandingsMove.BiggestClimb(m) ?? "" : "";
    public bool ShowBiggestClimb => BiggestClimbLine.Length > 0;
    // Round-intro moment (3.40): the first question of a round gets a big title band.
    public bool ShowRoundIntro => !Host.Revealed && Host.QuestionInRound.N == 1;
    // Reveal choreography (3.38): the correct option index once revealed (else null).
    public int? RevealCorrectIndex => Host.Revealed && !Host.CurrentIsPoll && Host.Current is { } q ? q.CorrectIndex : null;   // a poll lights no "right" bar
    public bool IsPoll => Host.CurrentIsPoll;
    /// A3.13: the key was fixed after reveal and the scores were redone.
    public string RescoreNote => Host.RescoreNote ?? "";
    public bool HasRescoreNote => Host.RescoreNote is not null;
    public string? CurrentRoundNote => Host.CurrentRoundNote;
    /// The clip attached to the question on screen (audio/video round), or null.
    public string? CurrentClipPath => Host.CurrentClipPath;
    public bool HasClip => Host.CurrentClipPath is not null;
    /// The round HAS clips but this question's has moved or been deleted. Shown as
    /// an explicit warning rather than a play button that does nothing — a host
    /// discovers a dead control mid-round, with a room watching.
    public bool ClipMissing => Host.CurrentClipMissing;
    public string ClipName => Host.CurrentClipPath is { } p ? System.IO.Path.GetFileName(p) : "";
    /// Decision 060: whether the phones have this clip too — "On phones too · 1.2 MB",
    /// "On phones by link", or why not.
    public string MediaNote => Host.MediaNote ?? "";
    public bool HasMediaNote => Host.MediaNote is not null;
    public Task CueMedia() => Host.CueMedia();
    public bool HasRoundNote => Host.CurrentRoundNote is not null;
    public string? CurrentQuestionNote => Host.CurrentQuestionNote;
    public bool HasQuestionNote => Host.CurrentQuestionNote is not null;
    /// The correct option text (shown big on the projector at reveal).
    public string? RevealAnswer => Host.Current is { } q ? LiveScoring.AnswerLine(q) : null;
    /// The story/fact behind the answer, shown on the big screen at reveal (3.42) —
    /// parity with the join client's reveal card.
    public string? RevealStory => Host.Revealed && Host.Current is { Explanation.Length: > 0 } q ? q.Explanation : null;
    public bool HasRevealStory => RevealStory is not null;
    /// The charter on the big screen and in the cockpit: the article the fact came from.
    public string? RevealSource => Host.Revealed && Host.Current is { } q && !string.IsNullOrWhiteSpace(q.SourceTitle)
        ? $"From Wikipedia · {q.SourceTitle.Trim()}" : null;
    public bool HasRevealSource => RevealSource is not null;
    public System.Uri? RevealSourceUrl => Host.Revealed && Host.Current?.SourceUrl is { Length: > 0 } u && System.Uri.TryCreate(u, System.UriKind.Absolute, out var uri) ? uri : null;

    public bool CanGoBack => Host.CanGoBack;
    public int? SecondsRemaining => Host.SecondsRemaining;
    public bool HasFlags => Host.HasFlags;

    // Wave D venue branding (big screen).
    public bool HasLeadCapture => !string.IsNullOrWhiteSpace(Host.LeadCaptureUrl);
    public string? LeadCaptureUrl => Host.LeadCaptureUrl;
    public bool HasSponsor => !string.IsNullOrWhiteSpace(Host.Sponsor);
    public string SponsorLine => $"Brought to you by {Host.Sponsor}";
    /// The colour an event with no brand set actually paints on the big screen.
    /// The editor's swatch reads this too, so an empty field shows the truth.
    /// The cross-platform coral (D5), the same value as BrandCoral in App.axaml. It lives
    /// here as TEXT because it is the default of a host-entered hex field, not a UI colour.
    public const string DefaultBrandHex = "#FF5C5C";

    public Avalonia.Media.IBrush BrandBrush
    {
        get
        {
            try
            {
                if (!string.IsNullOrWhiteSpace(Host.BrandHex))
                    return new Avalonia.Media.SolidColorBrush(Avalonia.Media.Color.Parse(Host.BrandHex!));
            }
            catch { /* fall through to the brand default */ }
            // No host brand: the default coral is drawn AS TEXT on the big screen (the
            // title, the code), so use coral's text token in the Big Screen theme — the
            // fill #FF5C5C is 2.74:1 on a light slide (DARK-MODE-DESIGN §5.1).
            return Services.Tok.Brush(Services.Tok.CoralText,
                Services.Appearance.ProjectorVariant(Services.GameData.Shared.Value.Settings));
        }
    }
    public bool IsLocked => Host.Locked;
    /// The answer window has hit its deadline and isn't locked yet — cue auto-lock.
    public bool AutoLockDue => Host.SecondsRemaining == 0 && !Host.Locked && !Host.Revealed;
    public string FlagLine => Host.FlaggedCount == 1
        ? "1 team left the app this question"
        : $"{Host.FlaggedCount} teams left the app this question";

    /// Big-screen chrome (3.42): "Question X of Y · N players".
    public string QuestionChrome
    {
        get
        {
            var (n, of) = Host.QuestionInRound;
            var players = Host.PlayerCount;
            var chrome = $"Question {n} of {of} · {players} player{(players == 1 ? "" : "s")}";
            if (Host.Current is { } q) chrome += $" · {DifficultyLabel(q.Difficulty)}";
            if (Host.RoundPointsPerCorrect is { } rp) chrome += $" · {rp} pts a question";   // A2.11
            return chrome;
        }
    }

    /// Coarse difficulty band for the big-screen chrome (1–2 easy, 3 medium, 4–5 hard).
    private static string DifficultyLabel(int d) => d <= 2 ? "Easy" : d == 3 ? "Medium" : "Hard";

    // Winner celebration (3.41) — top of the ordered standings.
    public bool HasWinner => Host.Standings.Count > 0;
    public string WinnerLine => Host.Standings.Count > 0 ? $"{Host.Standings[0].Name} wins the night" : "";

    public Task StartHosting() => Host.Start();
    /// G5: the room picked a cell. Republishes so the joiners get the question,
    /// exactly as Next() does — a pick that changes the host's screen and not the
    /// phones is a round the room cannot answer.
    public async Task PickBoardCell(string categoryId, int tier)
    {
        await Host.PickBoardCellAsync(categoryId, tier);   // no-op if missing or already taken
        OnPropertyChanged(string.Empty);
    }

    /// G5: back to the grid for the next pick.
    public void ReturnToBoard()
    {
        Host.ReturnToBoard();
        OnPropertyChanged(string.Empty);
    }

    // ---- G6 the phone remote -------------------------------------------------
    // The net layer decides whether a command is ACCEPTED (PIN, known verb, unseen
    // id). This only says what the verbs MEAN, routed through the SAME actions the
    // cockpit buttons use — so a remote can never reach a path the laptop cannot.
    public string RemotePin => Host.Net.RemotePin;
    public bool RemotePaired => RemotePin.Length > 0;
    public string RemoteLabel => RemotePaired ? $"Remote PIN {RemotePin}" : "Phone remote";

    public void ToggleRemote()
    {
        if (RemotePaired) Host.Net.StopRemote(); else Host.Net.StartRemote();
        OnPropertyChanged(nameof(RemotePin));
        OnPropertyChanged(nameof(RemotePaired));
        OnPropertyChanged(nameof(RemoteLabel));
    }

    private async Task RunRemoteVerb(string verb)
    {
        switch (verb)
        {
            case "reveal": if (!Host.Revealed) await Host.Reveal(); break;
            case "next":   await Host.Next(); break;
            case "skip":   await Host.SkipNext(); break;
            case "scores": ToggleHold(); break;
            case "board":  if (Host.IsBoardRound) { ReturnToBoard(); } break;
            default: break;   // Core already refused anything unknown
        }
        OnPropertyChanged(string.Empty);
    }

    public Task Reveal() => Host.Reveal();
    public async Task Next()
    {
        await Host.Next();
        // A3.9 (punch list 11): a wager round opens on the STANDINGS — a table stakes
        // knowing where it stands. The host hides them when the tables are ready.
        if (Host.CurrentStage == LiveNightHost.Stage.Playing && Host.IsWagerRound && Host.QuestionInRound.N == 1) HoldStandings = true;
    }
    public Task Lock() => Host.Lock();
    public Task Skip() => Host.SkipNext();
    public Task Back() => Host.GoBack();
    public Task StartTimer(int seconds) => Host.StartTimer(seconds);
    public Task AddTime(int seconds) => Host.AddTime(seconds);
    public Task ClearTimer() => Host.ClearTimer();
    public Task Adjust(string uid, int delta) => Host.AdjustScore(uid, delta);
    public Task Close() => Host.Close();

    /// The unified standings as CSV text (Wave C export).
    public string StandingsCsv() => LiveExport.StandingsCsv(Host.Standings);
    public bool HasStandings => Host.Standings.Count > 0;

    // Name moderation gate (3.26) — projector uses the moderated names.
    public System.Collections.Generic.IReadOnlyList<LiveHostNet.Joined> ModeratedStandings => Host.ModeratedStandings;
    public void ToggleHidden(string uid) => Host.ToggleHidden(uid);
    public bool IsHidden(string uid) => Host.IsHidden(uid);
    public Task MergeTeams(string intoUid, string fromUid) => Host.MergeTeams(intoUid, fromUid);
    public Task RemoveTeam(string uid) => Host.RemoveTeam(uid);   // drop a duplicate/departed team (macOS parity)
    public void AddPaperTeam(string name) => Host.AddPaperTeam(name); // in-room paper team (3.29)

    // Free-text review (3.21) — accept a borderline typed answer.
    public System.Collections.Generic.IReadOnlyList<TextReviewRow> TextReview => Host.TextReview;
    public Task AcceptText(string uid) => Host.AcceptText(uid);
    public Task AcceptTextForAll(string text) => Host.AcceptTextForAll(text);
    public string AnswersCsv() => LiveExport.AnswersCsv(Host.AnswerLog);
    /// A3.11: the night read back from the answer sheet (no backend).
    public LiveNightReport Report => LiveNightReport.From(Host.AnswerLog, Host.Standings.Count);
    public bool HasAnswerLog => Host.AnswerLog.Count > 0;

    // Tie-break (3.24) — brains-only manual pick among the tied leaders.
    public bool HasTie => Host.HasTie;
    public System.Collections.Generic.IReadOnlyList<LiveHostNet.Joined> TiedLeaders => Host.TiedLeaders;
    public Task BreakTie(string uid) => Host.BreakTie(uid);
    public Task RenameTeam(string uid, string name) => Host.Net.Rename(uid, name);   // A3.12
    public Task BreakTieClosest(double target, System.Collections.Generic.IReadOnlyDictionary<string, double> guesses) => Host.BreakTieClosest(target, guesses);
    /// 3.59: "45 s · 3 pts for this one" when the builder set an override, else "".
    public string QuestionOverrideLine
    {
        get
        {
            var parts = new System.Collections.Generic.List<string>();
            if (Host.CurrentQuestionTimer is { } t) parts.Add($"{t} s");
            if (Host.CurrentQuestionPoints is { } p) parts.Add($"{p} pt{(p == 1 ? "" : "s")}");
            return parts.Count == 0 ? "" : string.Join(" · ", parts) + " for this one";
        }
    }
    public bool HasQuestionOverride => QuestionOverrideLine.Length > 0;
    /// A2.11: a double-points round, shown when no per-question override already names the points.
    public string RoundPointsLine => Host.RoundPointsPerCorrect is { } p && Host.CurrentQuestionPoints is null ? $"{p} pts a question this round" : "";
    public bool HasRoundPointsLine => RoundPointsLine.Length > 0;
}
