using System.Text.Json;
using System.Text.RegularExpressions;

namespace OidcDemo.Configuration;

/// <summary>Checks the issuer's access-token-only contract. See docs/adapting-identity-providers.md.</summary>
public sealed class AccessTokenCheck
{
    private static readonly Regex ClaimName = new(@"\A[A-Za-z_][A-Za-z0-9_-]*\z");
    private readonly HashSet<Requirement> requirements = [];

    public AccessTokenCheck(string? setting)
    {
        if (setting is null || setting.Any(char.IsControl)) throw InvalidSetting();
        foreach (var entry in setting.Split(','))
        {
            var equals = entry.IndexOf('=');
            var claim = (equals < 0 ? entry : entry[..equals]).Trim();
            var expected = equals < 0 ? null : entry[(equals + 1)..].Trim();
            if (!ClaimName.IsMatch(claim) ||
                (expected is not null && !IsLiteral(expected)) ||
                !requirements.Add(new Requirement(claim, expected)))
            {
                throw InvalidSetting();
            }
        }
    }

    public static JsonDocument ReadClaims(ReadOnlyMemory<byte> payload) =>
        JsonDocument.Parse(payload, new JsonDocumentOptions { AllowDuplicateProperties = false });

    public bool Matches(JsonElement claims) =>
        claims.ValueKind == JsonValueKind.Object &&
        requirements.All(rule => claims.TryGetProperty(rule.Claim, out var value) && rule.Matches(value));

    private static bool IsLiteral(string value) =>
        value.Length > 0 && !value.Any(c => "=!<>()\"'\\|*?".Contains(c)) &&
        !value.Contains("&&", StringComparison.Ordinal);

    private static InvalidOperationException InvalidSetting() =>
        new("Invalid or missing OIDC_ACCESS_TOKEN_CHECK");

    private sealed record Requirement(string Claim, string? Expected)
    {
        public bool Matches(JsonElement value)
        {
            if (value.ValueKind == JsonValueKind.String)
            {
                var text = value.GetString();
                return !string.IsNullOrWhiteSpace(text) &&
                    (Expected is null || string.Equals(Expected, text, StringComparison.Ordinal));
            }

            if (Expected is null || value.ValueKind != JsonValueKind.Array) return false;
            var found = false;
            foreach (var item in value.EnumerateArray())
            {
                if (item.ValueKind != JsonValueKind.String) return false;
                var text = item.GetString();
                if (string.IsNullOrWhiteSpace(text)) return false;
                if (string.Equals(Expected, text, StringComparison.Ordinal)) found = true;
            }
            return found;
        }
    }
}
