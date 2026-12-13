using System.IdentityModel.Tokens.Jwt;
using System.Text.Json;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using OidcDemo.PresentationLayer;

namespace OidcDemo.Configuration;

internal static class JwtPolicy
{
    public static JwtBearerEvents Events(AccessTokenCheck purpose) => new()
    {
        OnTokenValidated = context =>
        {
            if (context.SecurityToken is not JwtSecurityToken token || string.IsNullOrWhiteSpace(token.Subject))
            {
                context.Fail("Expected a user access token for this API.");
                return Task.CompletedTask;
            }

            try
            {
                // Read the verified payload once for exact types and duplicate-member rejection.
                using var payload = AccessTokenCheck.ReadClaims(Base64UrlEncoder.DecodeBytes(token.RawPayload));
                if (!purpose.Matches(payload.RootElement))
                {
                    context.Fail("The access-token purpose check failed.");
                    return Task.CompletedTask;
                }

                // JWT Bearer projects string arrays and scalars to claims. Check shape before native policy evaluation.
                // To adapt the claim name, update this check and Program.cs. See docs/adapting-identity-providers.md.
                var properties = payload.RootElement.EnumerateObject()
                    .Where(property => property.NameEquals("permissions")).ToArray();
                var valid = properties.Length == 1 && properties[0].Value.ValueKind == JsonValueKind.Array &&
                    properties[0].Value.EnumerateArray().All(item => item.ValueKind == JsonValueKind.String);
                foreach (var identity in context.Principal!.Identities)
                    foreach (var permission in identity.Claims.Where(c =>
                        string.Equals(c.Type, "permissions", StringComparison.OrdinalIgnoreCase) &&
                        (!valid || c.Type != "permissions")).ToArray())
                        identity.RemoveClaim(permission);
            }
            catch (JsonException)
            {
                context.Fail("Invalid access-token payload.");
            }
            return Task.CompletedTask;
        },
        OnChallenge = context =>
        {
            context.HandleResponse();
            context.Response.Headers.WWWAuthenticate = "Bearer";
            return ApiProblems.WriteAsync(context.HttpContext, 401);
        },
        OnForbidden = context => ApiProblems.WriteAsync(context.HttpContext, 403)
    };
}
