namespace OidcDemo.Configuration;

public sealed record DemoSettings(string Issuer, string ClientId, string Audience)
{
    public bool IsValid() =>
        Uri.TryCreate(Issuer, UriKind.Absolute, out var uri) && uri.Scheme == Uri.UriSchemeHttps &&
        uri.Host.Length > 0 && uri.Port != 0 && uri.UserInfo.Length == 0 &&
        uri.Query.Length == 0 && uri.Fragment.Length == 0 &&
        !string.IsNullOrWhiteSpace(ClientId) && !string.IsNullOrWhiteSpace(Audience);
}
