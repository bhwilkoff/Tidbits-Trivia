using System.Linq;
using Tidbits.Core.Networking;
using Xunit;

namespace Tidbits.HeadlessTests;

/// G6 — the host's phone remote. The SAME cases as Swift
/// TidbitsTriviaTests/LiveRemoteTests.swift.
public class LiveRemoteTest
{
    private static RemoteCommand Cmd(int id, string verb, string pin = "123456") =>
        new() { Id = id, Verb = verb, Pin = pin };

    [Fact]
    public void A_valid_command_is_accepted() =>
        Assert.True(LiveRemote.Accepted(Cmd(1, "next"), "123456", 0));

    [Fact]
    public void The_wrong_pin_is_refused() =>
        // The room code is on the projector; every player has it.
        Assert.False(LiveRemote.Accepted(Cmd(1, "next", "000000"), "123456", 0));

    [Fact]
    public void A_host_with_no_pin_accepts_nothing() =>
        // Not-yet-paired must fail closed, not open.
        Assert.False(LiveRemote.Accepted(Cmd(1, "next", ""), "", 0));

    [Fact]
    public void A_replayed_command_is_refused()
    {
        Assert.True(LiveRemote.Accepted(Cmd(5, "next"), "123456", 4));
        Assert.False(LiveRemote.Accepted(Cmd(5, "next"), "123456", 5));
    }

    [Fact]
    public void An_out_of_order_command_is_refused() =>
        Assert.False(LiveRemote.Accepted(Cmd(3, "next"), "123456", 7));

    [Fact]
    public void An_unknown_verb_is_refused()
    {
        Assert.False(LiveRemote.Accepted(Cmd(1, "endnight"), "123456", 0));
        Assert.False(LiveRemote.Accepted(Cmd(1, ""), "123456", 0));
    }

    [Fact]
    public void The_remote_is_a_clicker_not_a_second_cockpit()
    {
        Assert.Equal(new[] { "board", "next", "reveal", "scores", "skip" }, LiveRemote.Verbs.OrderBy(v => v));
        foreach (var v in new[] { "setscore", "removeteam", "editquestion", "endnight" })
            Assert.DoesNotContain(v, LiveRemote.Verbs);
    }

    [Fact]
    public void A_reconnecting_remote_resumes_from_the_hosts_counter()
    {
        Assert.Equal(10, LiveRemote.NextId(9));
        Assert.True(LiveRemote.Accepted(Cmd(LiveRemote.NextId(9), "reveal"), "123456", 9));
    }

    [Fact]
    public void A_pin_is_six_digits()
    {
        for (int i = 0; i < 50; i++)
        {
            var p = LiveRemote.MakePin();
            Assert.Equal(6, p.Length);
            Assert.All(p, c => Assert.True(char.IsDigit(c)));
        }
    }

    [Fact]
    public void Five_wrong_pins_rest_the_remote_for_a_minute_then_the_right_one_works()
    {
        var gate = new RemoteGate();
        var start = new System.DateTime(2026, 1, 1, 0, 0, 0, System.DateTimeKind.Utc);
        for (int i = 1; i <= RemoteGate.Tries; i++)
            Assert.False(gate.Admits(Cmd(i, "next", $"00000{i}"), "123456", 0, start));
        Assert.False(gate.Admits(Cmd(999, "next", ""), "", 0, start.AddSeconds(1)));   // remote switched off
        Assert.False(gate.Admits(Cmd(9, "next"), "123456", 0, start.AddSeconds(59)));
        // The refused press stays refused; the next one runs.
        Assert.False(gate.Admits(Cmd(9, "next"), "123456", 0, start.AddSeconds(61)));
        Assert.True(gate.Admits(Cmd(10, "next"), "123456", 0, start.AddSeconds(62)));
    }

    [Fact]
    public void Someone_elses_wrong_pins_do_not_stop_a_phone_that_is_already_paired()
    {
        var gate = new RemoteGate();
        var now = new System.DateTime(2026, 1, 1, 0, 0, 0, System.DateTimeKind.Utc);
        Assert.True(gate.Admits(Cmd(1, "next") with { From = "host" }, "123456", 0, now));
        for (int i = 1; i <= RemoteGate.Tries; i++)
            Assert.False(gate.Admits(Cmd(i, "next", $"00000{i}") with { From = "guest" }, "123456", 1, now));
        Assert.False(gate.Admits(Cmd(2, "next") with { From = "guest" }, "123456", 1, now));
        Assert.True(gate.Admits(Cmd(3, "next") with { From = "host" }, "123456", 1, now));
    }

    [Fact]
    public void One_bad_command_read_many_times_is_one_try()
    {
        var gate = new RemoteGate();
        for (int i = 0; i < 20; i++) Assert.False(gate.Admits(Cmd(1, "next", "000000"), "123456", 0, System.DateTime.UtcNow));
        Assert.True(gate.Admits(Cmd(2, "next"), "123456", 0, System.DateTime.UtcNow));
    }

    [Theory]
    [InlineData("https://en.wikipedia.org/wiki/Lydia", true)]
    [InlineData("javascript:alert(1)", false)]
    [InlineData("file:///C:/Windows/System32/calc.exe", false)]
    [InlineData("ms-settings:privacy", false)]
    [InlineData("http://example.com", false)]
    [InlineData("/relative", false)]
    [InlineData("", false)]
    [InlineData(null, false)]
    public void A_source_link_opens_only_when_it_is_a_web_page(string? link, bool opens) =>
        Assert.Equal(opens, Tidbits.Core.Models.WebLink.Page(link) is not null);
}
