using System.IdentityModel.Tokens.Jwt;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using OidcDemo.BusinessLayer;
using OidcDemo.Configuration;
using OidcDemo.PresentationLayer;

var builder = WebApplication.CreateBuilder(args);
var settings = new DemoSettings(
    builder.Configuration["OIDC_ISSUER"] ?? builder.Configuration["Oidc:Issuer"]!,
    builder.Configuration["OIDC_CLIENT_ID"] ?? builder.Configuration["Oidc:ClientId"]!,
    builder.Configuration["OIDC_AUDIENCE"] ?? builder.Configuration["Oidc:Audience"]!);
if (!settings.IsValid()) throw new InvalidOperationException("Invalid OIDC_ISSUER, OIDC_CLIENT_ID, OIDC_AUDIENCE");
// Require the issuer's access-token-only contract at startup. See docs/adapting-identity-providers.md.
var purpose = new AccessTokenCheck(builder.Configuration["OIDC_ACCESS_TOKEN_CHECK"]);
builder.Services.AddSingleton(settings);
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.Authority = settings.Issuer;
        options.RequireHttpsMetadata = true;
        options.Audience = settings.Audience;
        options.MapInboundClaims = false;
        options.IncludeErrorDetails = false;
        // JsonWebTokenHandler requires a string azp during parsing. JwtSecurityTokenHandler
        // lets the configured purpose rules evaluate the original JSON, including string arrays.
        options.UseSecurityTokenValidators = true;
        var metadataAddress = new Uri(settings.Issuer.TrimEnd('/') + "/.well-known/openid-configuration");
        options.MetadataAddress = metadataAddress.AbsoluteUri;
        options.BackchannelHttpHandler = new DiscoveryIssuerCheck(settings.Issuer, metadataAddress);
        options.BackchannelTimeout = TimeSpan.FromSeconds(8);
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            IssuerValidator = (issuer, _, _) => issuer == settings.Issuer
                ? issuer : throw new SecurityTokenInvalidIssuerException(),
            ValidateAudience = true,
            IgnoreTrailingSlashWhenValidatingAudience = false,
            ValidateLifetime = true,
            RequireExpirationTime = true,
            RequireSignedTokens = true,
            ValidateIssuerSigningKey = true,
            // Adapt only to a documented trusted asymmetric algorithm. See docs/adapting-identity-providers.md.
            ValidAlgorithms = ["RS256"],
            TypeValidator = (type, token, parameters) =>
                type is "JWT" or "at+jwt" or "application/at+jwt" ||
                (string.IsNullOrEmpty(type) && token is JwtSecurityToken jwt &&
                    !jwt.Header.ContainsKey("typ"))
                    ? type ?? "" : throw new SecurityTokenInvalidTypeException(),
            ClockSkew = TimeSpan.FromSeconds(30)
        };
        options.Events = JwtPolicy.Events(purpose);
    });

// Enforce application permissions independently of the SPA. See docs/adapting-identity-providers.md.
builder.Services.AddAuthorization(options =>
{
    options.AddPolicy("ReadCustomer", p => p.RequireClaim("permissions", "read:customer"));
    options.AddPolicy("ReadAdminMessages", p => p.RequireClaim("permissions", "read:admin-messages"));
});

builder.Services.AddSingleton<MessageService>();
builder.Services.AddControllers(options => options.ReturnHttpNotAcceptable = true)
    .ConfigureApiBehaviorOptions(options => options.SuppressMapClientErrors = true);
builder.Services.AddExceptionHandler<ApiProblems>();
builder.Services.AddProblemDetails();

var app = builder.Build();
app.UseExceptionHandler();
app.UseStatusCodePages(context => ApiProblems.WriteAsync(context.HttpContext, context.HttpContext.Response.StatusCode));
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers().RequireAuthorization();
app.Run();
