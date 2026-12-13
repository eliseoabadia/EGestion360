using System.Text;
using System.Text.RegularExpressions;

namespace EG.Common.Util;

/// <summary>Repairs known UTF-8/Latin-1 display sequences without rewriting historical data.</summary>
public static partial class LegacyTextDisplay
{
    public static string Normalize(string? value) => string.IsNullOrEmpty(value)
        ? value ?? string.Empty
        : LegacySequence().Replace(value, match => Encoding.UTF8.GetString(Encoding.Latin1.GetBytes(match.Value)));

    [GeneratedRegex("[ÃÂ][\\u0080-\\u00BF]")]
    private static partial Regex LegacySequence();
}
