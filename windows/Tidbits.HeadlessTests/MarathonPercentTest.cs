using Tidbits.Core.Models;
using Xunit;

namespace Tidbits.HeadlessTests;

public class MarathonPercentTest
{
    // MEASURES (copy): the Marathon result states the change its two percents show, +9% from 65% to 74%
    // IF RED (2): fix before merging; the screen would state a wrong figure beside the right ones
    // SEEN RED: windows/Tidbits.Core/Models/MarathonModels.cs: `Percent - earlier.Percent` -> `(int)Math.Round((Accuracy - earlier.Accuracy) * 100)`
    // EXPECTS: docs/SCREENS.md, Marathon result: "Score, accuracy, and the change since last time"
    [Fact]
    public void The_change_since_last_run_is_the_difference_of_the_percents_shown()
    {
        static MarathonScore Run(int correct) => new() { Correct = correct, Total = 200 };
        Assert.Equal(65, Run(130).Percent);
        Assert.Equal(74, Run(147).Percent);
        Assert.Equal(9, Run(147).PercentChangeSince(Run(130)));
    }
}
