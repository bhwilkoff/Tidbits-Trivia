#if SHOTS
using Tidbits.Core.Data;
using Tidbits.Core.Models;

namespace Tidbits.Core.Shots;

/// Invented people, games, and facts for the screen capture build. Nothing here is anyone's.
public static class ShotsData
{
    private static Question Made(int n, string category, string prompt, string story, params string[] options) => new()
    {
        Id = $"shots-{n}", Prompt = prompt, Options = options, CorrectIndex = 0, CategoryId = category,
        Difficulty = 1 + n % 5, Explanation = story, SourceTitle = "Made for pictures", TemplateId = "shots",
    };

    public static readonly IReadOnlyList<Question> Questions = new[]
    {
        Made(1, "science", "Which planet has the shortest day?", "Jupiter turns once in under ten hours.", "Jupiter", "Mars", "Venus", "Neptune"),
        Made(2, "geography", "Which river runs through Vienna?", "The Danube passes through four capital cities.", "The Danube", "The Rhine", "The Elbe", "The Seine"),
        Made(3, "arts", "Who wrote the novel Middlemarch?", "George Eliot was the pen name of Mary Ann Evans.", "George Eliot", "Jane Austen", "Thomas Hardy", "Emily Brontë"),
        Made(4, "science", "Which metal is liquid at room temperature?", "Mercury melts far below freezing.", "Mercury", "Gallium", "Lead", "Tin"),
        Made(5, "history", "In which city is the Alhambra?", "The Alhambra overlooks Granada from the Sabika hill.", "Granada", "Seville", "Córdoba", "Toledo"),
        Made(6, "music", "How many strings does a standard violin have?", "A violin is tuned in fifths.", "Four", "Five", "Six", "Three"),
        Made(7, "history", "Which wall divided a city until 1989?", "The Berlin Wall opened in November 1989.", "The Berlin Wall", "Hadrian's Wall", "The Great Wall", "The Western Wall"),
        Made(8, "geography", "What is the largest ocean?", "The Pacific covers about a third of the planet.", "Pacific", "Atlantic", "Indian", "Arctic"),
        Made(9, "sports", "How many players does a volleyball team have on court?", "Six players rotate clockwise.", "Six", "Five", "Seven", "Nine"),
        Made(10, "screen", "What do we call the list of names at the end of a film?", "Credits name the people who made it.", "Credits", "Trailer", "Prologue", "Storyboard"),
        Made(11, "business", "What does a balance sheet balance?", "Assets equal liabilities plus equity.", "Assets and claims", "Cash and sales", "Costs and prices", "Stock and time"),
        Made(12, "arts", "Which color do blue and yellow paint make?", "Painters mix them into green.", "Green", "Purple", "Orange", "Brown"),
    };

    public static QuestionSources Sources() => new()
    {
        Corpus = new CorpusDatabase(Questions),
        Difficulty = new DifficultyOverlay(),
        Enrichment = new Dictionary<GameMode, JsonQuestionSource>(),
    };
}
#endif
