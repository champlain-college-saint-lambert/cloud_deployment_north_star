using System.Text.Json;

namespace OidcDemo.Configuration;

// JWT Bearer retrieves and caches metadata. Its retriever does not bind the discovery issuer to Authority.
internal sealed class DiscoveryIssuerCheck(string issuer, Uri metadataAddress)
    : DelegatingHandler(new SocketsHttpHandler())
{
    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var fetchingDiscovery = request.RequestUri == metadataAddress;
        var response = await base.SendAsync(request, cancellationToken);
        if (!fetchingDiscovery || !response.IsSuccessStatusCode) return response;

        try
        {
            var content = await response.Content.ReadAsStringAsync(cancellationToken);
            using var metadata = JsonDocument.Parse(content);
            if (!metadata.RootElement.TryGetProperty("issuer", out var metadataIssuer) ||
                metadataIssuer.ValueKind != JsonValueKind.String || metadataIssuer.GetString() != issuer)
                throw new HttpRequestException("OIDC discovery issuer does not match the configured issuer.");
            return response;
        }
        catch
        {
            response.Dispose();
            throw;
        }
    }
}
